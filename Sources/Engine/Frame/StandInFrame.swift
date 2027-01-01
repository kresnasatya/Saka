import Foundation

// MARK: - StandInFrame

struct StandInFrame {
    private var nodes: PaintNodes
    private var layout: StandInLayout
    private var rest: StandInRest
    private let rules: StandInRules

    init(_ page: PaintPage, rules: StandInRules) {
        self.nodes = page.document.nodes
        self.layout = StandInLayout(tree: page.tree, size: page.view.place.size)
        self.rest = StandInRest(id: page.document.id, marks: page.document.marks, media: page.document.media, view: page.view)
        self.rules = rules
    }

    var scroll: CGFloat { rest.view.scroll }

    var animates: Bool { !rest.marks.index.animations.isEmpty }

    var page: PaintPage {
        return PaintPage(
            document: PaintDocument(id: rest.id, nodes: nodes, marks: rest.marks, media: rest.media), tree: layout.tree, view: rest.view
        )
    }

    // MARK: - Animations

    mutating func animate(to time: TimeInterval, _ trace: RenderTrace) -> StandInStep {
        var step: StandInStep = StandInStep()
        var changes: StandInChanges = StandInChanges(nodeCount: nodes.styles.count)
        for id: NodeID in rest.marks.index.animations.nodes where id.index < nodes.styles.count && nodes.snapshot.index(of: id) != nil {
            for key: AnimationKey in Array(rest.marks.index.animations[id].keys) {
                guard let value: AnimatedValue = rest.marks.index.animations.advance(key, of: id, to: time) else { continue }
                let property: StyleProperty = key.property
                nodes.styles[id.index].set(value, for: property, marks: &changes.marks[id.index])
                if property == .transform || property == .opacity {
                    step.effects[NodeKey(document: rest.id, node: id)] = effect(of: id)
                } else {
                    step.repaints = true
                    if property.affectsLayout { changes.flags.formUnion([.treeDirty, .forced]) }
                }
                if StyleProperty.inherited.contains(property) { changes.markChildren(of: id, in: nodes.snapshot) }
            }
        }
        if changes.restyles || !changes.flags.isEmpty { render(changes, trace) }
        return step
    }

    // MARK: - Hover

    mutating func hover(at point: Point?, time: TimeInterval, _ trace: RenderTrace) -> StandInStep {
        let hit: LayoutHit? = point.flatMap({ hitTester.hitTest(layout.tree.rootID, x: $0.x, y: $0.y) })
        let chain: [NodeID] = hoveredElements(from: hit?.dom)
        let overText: Bool = hit.map({ layout.tree.showsTextCursor(at: $0) }) ?? false
        var step: StandInStep = StandInStep()
        var changes: StandInChanges = StandInChanges(nodeCount: nodes.styles.count)
        let entering: Set<NodeID> = Set(chain)
        for index: Int in nodes.snapshot.nodes.indices {
            guard let node: StyleNode = nodes.snapshot.nodes[index], index < changes.marks.count else { continue }
            let isHovered: Bool = entering.contains(node.identity.id)
            guard node.state.interaction.isHovered != isHovered else { continue }
            nodes.snapshot.nodes[index]?.state.interaction.isHovered = isHovered
            changes.mark(index, in: nodes.snapshot)
        }
        if changes.restyles {
            if rules.pointerReachesOthers {
                rules.updateHas(in: &nodes.snapshot)
                changes.markAll(in: nodes.snapshot)
            }
            changes.flags.formUnion([.treeDirty, .forced])
            step.repaints = true
            step.started = begin(render(changes, trace), at: time)
        }
        let styles: [StyleFields] = nodes.styles
        step.cursor = CursorKind.inherited(along: chain, declared: { styles[$0.index].unknownValue("cursor") }).resolved(overText: overText)
        return step
    }

    private var hitTester: HitTester {
        let (styles, snapshot): ([StyleFields], StyleSnapshot) = (nodes.styles, nodes.snapshot)
        return HitTester(
            source: ScrolledTree(tree: layout.tree, offsets: rest.marks.scrollOffsets),
            receivesPointer: { (node: NodeID) -> Bool in
                let chain: UnfoldFirstSequence<NodeID> = sequence(first: node, next: { snapshot.flatParent(of: $0.index).map({ NodeID(index: $0) }) })
                return PointerEvents.used(along: chain, declared: { styles[$0.index].unknownValue("pointer-events") }) == .auto
            }
        )
    }

    private func hoveredElements(from hit: NodeID?) -> [NodeID] {
        var chain: [NodeID] = []
        var current: Int? = hit?.index
        while let index: Int = current {
            if nodes.snapshot.isElement(index) { chain.append(NodeID(index: index)) }
            current = nodes.snapshot.flatParent(of: index)
        }
        return chain
    }

    private mutating func begin(_ starts: StyleAnimationStarts, at time: TimeInterval) -> [StandInStart] {
        let transitions: [KeyframeStart] = starts.transitions.map({
            KeyframeStart(node: $0.node, key: .property($0.animation.property), animation: $0.animation)
        })
        return (transitions + starts.keyframes).map({ (start: KeyframeStart) -> StandInStart in
            var animation: StyleAnimation = start.animation
            animation.begin(at: time)
            _ = rest.marks.index.animations.add(animation, key: start.key, to: start.node)
            return StandInStart(node: NodeKey(document: rest.id, node: start.node), key: start.key, animation: animation)
        })
    }

    private func effect(of id: NodeID) -> EffectUpdate? {
        guard let box: LayoutID = layout.tree.primaryLayout(for: id), layout.tree.isBlock(box),
            let style: PaintEffectStyle = paintEffectStyle(nodes.styles[id.index].computed, animated: true)
        else { return nil }
        return EffectUpdate(style: style, isAnimatedTransform: rest.marks.index.animations.animates(.transform, id))
    }

    // MARK: - Passes

    @discardableResult
    private mutating func render(_ changes: StandInChanges, _ trace: RenderTrace) -> StyleAnimationStarts {
        if changes.flags.contains(.treeDirty) { layout.makeOwnTree(margin: rest.view.place.margin) }
        let watches: StyleWatches = StyleWatches(keyframes: rules.keyframes(running: rest.marks.index.animations), links: false)
        let input: RenderInput = RenderInput(
            style: StyleWork(
                styles: nodes.styles,
                marks: changes.marks,
                cascade: changes.restyles ? StyleRun(snapshot: nodes.snapshot, cascade: rules.cascade, watches: watches) : nil
            ),
            layout: LayoutWork(
                tree: layout.takeTree(), changes: layout.changes(nodes.styles.count), root: NodeID(index: nodes.snapshot.root), margin: rest.view.place.margin
            ),
            facts: RenderFacts(viewport: layout.size, flags: changes.flags.union(.onLane), trace: trace)
        )
        let result: RenderResult = RenderPass.run(input)
        for (slot, id): (Int, NodeID) in result.style.result.styled.ids.enumerated() {
            nodes.styles[id.index] = result.style.result.styled.fields[slot]
        }
        layout.install(result.layout)
        rest.view.epoch += 1
        return result.style.effects.animations
    }
}

// MARK: - StandInRest

private struct StandInRest {
    let id: DocumentID
    var marks: PaintMarks
    let media: PaintMedia
    var view: PaintView
}

// MARK: - StandInStep

struct StandInStep {
    var effects: [NodeKey: EffectUpdate] = [:]
    var repaints: Bool = false
    var cursor: CursorKind?
    var started: [StandInStart] = []
}

// MARK: - StandInStart

struct StandInStart {
    let node: NodeKey
    let key: AnimationKey
    let animation: StyleAnimation
}

// MARK: - StandInChanges

private struct StandInChanges {
    var marks: [StyleMarks]
    var flags: RenderFlags = []
    private(set) var restyles: Bool = false

    init(nodeCount: Int) {
        self.marks = Array(repeating: .clean, count: nodeCount)
    }

    mutating func mark(_ index: Int, in snapshot: StyleSnapshot) {
        restyles = true
        marks[index].markAll()
        markAround(index, in: snapshot)
    }

    mutating func markAll(in snapshot: StyleSnapshot) {
        for index: Int in marks.indices where index < snapshot.nodes.count && snapshot.nodes[index] != nil {
            marks[index].markAll()
            marks[index].markDirtyDescendants()
        }
    }

    mutating func markChildren(of id: NodeID, in snapshot: StyleSnapshot) {
        restyles = true
        for child: NodeID in snapshot.flatChildren(of: id.index) where child.index < marks.count { marks[child.index].markAll() }
        markAround(id.index, in: snapshot)
    }

    private mutating func markAround(_ index: Int, in snapshot: StyleSnapshot) {
        var current: Int? = index
        while let index: Int = current {
            marks[index].markDirtyDescendants()
            current = snapshot.flatParent(of: index)
        }
    }
}
