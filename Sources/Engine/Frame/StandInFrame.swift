import Foundation

// MARK: - StandInFrame

struct StandInFrame {
    private var nodes: PaintNodes
    private var layout: StandInLayout
    private var rest: StandInRest
    private let cascade: StyleCascade

    init(_ page: PaintPage, cascade: StyleCascade) {
        self.nodes = page.document.nodes
        self.layout = StandInLayout(tree: page.tree, size: page.view.place.size)
        self.rest = StandInRest(id: page.document.id, marks: page.document.marks, media: page.document.media, view: page.view)
        self.cascade = cascade
    }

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

    private func effect(of id: NodeID) -> EffectUpdate? {
        guard let box: LayoutID = layout.tree.primaryLayout(for: id), layout.tree.isBlock(box),
            let style: PaintEffectStyle = paintEffectStyle(nodes.styles[id.index].computed, animated: true)
        else { return nil }
        return EffectUpdate(style: style, isAnimatedTransform: rest.marks.index.animations.animates(.transform, id))
    }

    // MARK: - Passes

    private mutating func render(_ changes: StandInChanges, _ trace: RenderTrace) {
        if changes.flags.contains(.treeDirty) { layout.makeOwnTree(margin: rest.view.place.margin) }
        let watches: StyleWatches = StyleWatches(keyframes: nil, links: false)
        let input: RenderInput = RenderInput(
            style: StyleWork(
                styles: nodes.styles,
                marks: changes.marks,
                cascade: changes.restyles ? StyleRun(snapshot: nodes.snapshot, cascade: cascade, watches: watches) : nil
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
}

// MARK: - StandInChanges

private struct StandInChanges {
    var marks: [StyleMarks]
    var flags: RenderFlags = []
    private(set) var restyles: Bool = false

    init(nodeCount: Int) {
        self.marks = Array(repeating: .clean, count: nodeCount)
    }

    mutating func markChildren(of id: NodeID, in snapshot: StyleSnapshot) {
        restyles = true
        for child: NodeID in snapshot.flatChildren(of: id.index) where child.index < marks.count { marks[child.index].markAll() }
        var current: Int? = id.index
        while let index: Int = current {
            marks[index].markDirtyDescendants()
            current = snapshot.flatParent(of: index)
        }
    }
}
