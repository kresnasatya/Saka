import Foundation

// MARK: - PaintBuildSink

struct PaintBuildSink {
    var owners: [Frame] = []
    var scenes: [PaintFrame] = []
}

// MARK: - PaintSceneBuilder

@MainActor
struct PaintSceneBuilder {
    private(set) var sink: PaintBuildSink = PaintBuildSink()
    private var window: PaintWindow = .full
    private var document: SceneDocument

    init(dom: DOMTree) {
        self.document = SceneDocument(dom: dom)
    }

    mutating func build(
        root: LayoutID,
        tree: LayoutTree,
        frame: Frame,
        window: PaintWindow = .full
    ) -> Int {
        let parentWindow: PaintWindow = self.window
        self.window = window
        let index: Int = sink.scenes.count
        sink.owners.append(frame)
        sink.scenes.append(PaintFrame(document: frame.dom.id, nodes: [], epoch: frame.paintEpoch, revisions: []))

        var scene: PaintFrame = PaintFrame(document: frame.dom.id, nodes: [], epoch: frame.paintEpoch, revisions: [])
        scene.nodes.reserveCapacity(64)
        scene.revisions.reserveCapacity(64)
        let parentDocument: SceneDocument = document
        document = SceneDocument(
            dom: frame.dom,
            highlights: frame.selectionHighlights(in: LaidOutDocument(dom: frame.dom, tree: tree)),
            keptByTransforms: frame.boxesKeptByTransforms(in: tree)
        )
        appendNodes(tree, root, into: &scene)
        self.window = parentWindow
        document = parentDocument
        sink.scenes[index] = scene
        return index
    }

    // MARK: - Nodes

    private mutating func appendNodes(_ tree: LayoutTree, _ root: LayoutID, into scene: inout PaintFrame) {
        var open: [OpenSceneNode] = []
        if let node: OpenSceneNode = enter(tree, root, parent: nil, into: &scene) {
            open.append(node)
        }
        while let last: Int = open.indices.last {
            guard let child: LayoutID = open[last].contents.popNext() else {
                leave(tree, open.removeLast(), into: &scene)
                continue
            }
            if let scrollport: PaintWindow = open[last].contents.scrollport,
                !scrollport.intersects(tree.selfRect(child))
            { continue }
            if let node: OpenSceneNode = enter(tree, child, parent: open[last].slot.index, into: &scene) {
                open[last].contents.built.append(node.slot.index)
                open.append(node)
            }
        }
    }

    private mutating func enter(
        _ tree: LayoutTree,
        _ id: LayoutID,
        parent: Int?,
        into scene: inout PaintFrame
    ) -> OpenSceneNode? {
        guard !culledAtBuild(tree, id) else { return nil }
        let boxes: [InlineBox]? = tree.isLine(id) ? tree.currentInlineBoxes(id) : nil
        let index: Int = scene.nodes.count
        scene.nodes.append(placeholder(id: id, dom: tree.domID(of: id)))
        scene.revisions.append(0)
        var childIDs: [LayoutID] = tree.orderedChildren(of: id)
        if boxes != nil {
            childIDs.removeAll(where: { tree.isText($0) })
        }
        let outerWindow: PaintWindow = window
        if document.keptByTransforms.contains(id), !tree.isLine(id) {
            window = effects(of: document.ref(id, in: tree), isAnonymous: tree.isAnonymousBox(id)).windowInside(window)
        }
        let scrollport: PaintWindow? = scrollport(tree, id)
        if tree.isBlock(id) {
            window = window.scrolled(by: tree.blockScrollOffset(id, in: document.dom))
        }
        return OpenSceneNode(
            slot: SceneSlot(id: id, index: index, parent: parent),
            boxes: boxes,
            outerWindow: outerWindow,
            contents: OpenSceneContents(scrollport: scrollport, ids: childIDs)
        )
    }

    private mutating func leave(_ tree: LayoutTree, _ open: OpenSceneNode, into scene: inout PaintFrame) {
        let slot: SceneSlot = open.slot
        scene.nodes[slot.index] = makeNode(
            tree,
            slot.id,
            parent: slot.parent,
            children: open.contents.built,
            boxes: open.boxes
        )
        window = open.outerWindow
        scene.revisions[slot.index] = paintRevision(tree, slot.id, boxes: open.boxes)
    }

    private func scrollport(_ tree: LayoutTree, _ id: LayoutID) -> PaintWindow? {
        guard tree.isBlock(id), document.ref(id, in: tree).style.computed.layout.overflow == .scroll else {
            return nil
        }
        let paddingBox: Rect = tree.selfRect(id).inset(by: tree.borderWidths(id))
        return .scrollport(paddingBox, offset: tree.blockScrollOffset(id, in: document.dom))
    }

    private func paintRevision(
        _ tree: LayoutTree,
        _ id: LayoutID,
        boxes: [InlineBox]?
    ) -> UInt64 {
        guard tree.isLine(id), let boxes else {
            return document.ref(id, in: tree).style.revision
        }
        var style: UInt64 = 0xcbf2_9ce4_8422_2325
        for (index, box) in boxes.enumerated() {
            let owner: DOMRef = DOMRef(id: box.dom, dom: document.dom).inheritedStyleOwner
            style ^= owner.style.revision &+ UInt64(index) &* 0x9E37_79B9_7F4A_7C15
            style = style &* 0x0000_0100_0000_01B3
        }
        return style
    }

    private func culledAtBuild(_ tree: LayoutTree, _ id: LayoutID) -> Bool {
        guard window != .full, !document.keptByTransforms.contains(id) else { return false }
        switch tree.kind(id) {
        case .line:
            return !window.intersects(tree.lineInk(id))
        case .text:
            return !window.intersects(tree.selfRect(id))
        case .block:
            return tree[block: id].paint.ink.map({ !window.intersects($0) }) ?? false
        case .document, .embed:
            return false
        }
    }

    private mutating func makeNode(
        _ tree: LayoutTree,
        _ id: LayoutID,
        parent: Int?,
        children: [Int],
        boxes: [InlineBox]?
    ) -> PaintNode {
        let node: DOMRef = document.ref(id, in: tree)
        let isAnonymous: Bool = tree.isAnonymousBox(id)
        let shared: SharedStyle = isAnonymous
            ? anonymousStyle(in: node, holdsReplaced: tree.holdsReplacedElement(id))
            : node.style.shared
        return PaintNode(
            geometry: PaintGeometry(
                rect: tree.selfRect(id),
                frame: Rect(
                    left: tree.x(id),
                    top: tree.y(id),
                    right: tree.x(id) + tree.width(id),
                    bottom: tree.y(id) + tree.height(id)
                ),
                zoom: tree.zoom(id),
                border: tree.borderWidths(id)
            ),
            surface: PaintSurface(
                shared: shared,
                font: font(of: tree, id),
                effects: effects(of: node, isAnonymous: isAnonymous),
                state: PaintState(
                    forcedColors: usesForcedColors(node),
                    isFocusVisible: node.isFocusVisible,
                    isFocused: node.element?.isFocused ?? false
                )
            ),
            content: makeContent(tree, id, boxes: boxes),
            links: PaintLinks(
                id: id,
                dom: node.id,
                parent: parent,
                children: children
            )
        )
    }

    private func effects(of node: DOMRef, isAnonymous: Bool) -> PaintEffects {
        guard !isAnonymous else { return PaintEffects(style: nil, animatedTransform: false) }
        let movesNow: Bool = node.animates(.transform)
        return PaintEffects(
            style: paintEffectStyle(node.style.computed, animated: movesNow || node.animates(.opacity)),
            animatedTransform: movesNow
        )
    }

    private func anonymousStyle(in node: DOMRef, holdsReplaced: Bool) -> SharedStyle {
        var style: ComputedStyle = .inheriting(from: node.style.computed)
        if holdsReplaced { style.layout = node.style.computed.layout }
        return SharedStyle(style)
    }

    private func containingNode(of line: LayoutID, in tree: LayoutTree) -> NodeID {
        guard let block: LayoutID = tree.parentID(of: line), tree.isAnonymousRun(block),
            let container: LayoutID = tree.parentID(of: block)
        else { return tree.domID(of: line) }
        return tree.domID(of: container)
    }

    private func font(of tree: LayoutTree, _ id: LayoutID) -> BrowserFont {
        switch tree.kind(id) {
        case .text, .embed(.input):
            return tree.font(id)
        default:
            return inlineDefaultFont
        }
    }

    private mutating func makeContent(
        _ tree: LayoutTree,
        _ id: LayoutID,
        boxes: [InlineBox]?
    ) -> PaintContent {
        switch tree.kind(id) {
        case .document:
            return .document
        case .block:
            let offset: CGFloat = tree.blockScrollOffset(id, in: document.dom)
            var trailing: [DisplayOp] = tree.blockPaintScrollbar(id, scrolledBy: offset)
            tree.blockPaintCaret(id, scrolledBy: offset, into: &trailing)
            let node: DOMRef = document.ref(id, in: tree)
            let isVisible: Bool = node.style.computed.text.isVisible
            if isVisible, case .listItem = node.style.computed.layout.display, !tree.hasExtraNodes(id), !node.dom.skipsContents(node.id) {
                addMarker(of: id, node, in: tree, to: &trailing)
            }
            return .block(PaintBlock(
                shouldPaint: isVisible && tree.blockShouldPaint(id),
                scrollOffset: offset,
                extras: PaintBlockExtras(
                    backgroundImage: tree.isAnonymousRun(id) ? nil : node.element?.backgroundImage,
                    trailing: isVisible ? trailing : []
                )
            ))
        case .line:
            let inlineBoxes: [DisplayOp] = lineInlineBoxes(tree, id, boxes)
            let selection: [DisplayOp] = selectionHighlightOps(document.highlights[id] ?? [])
            return .line(PaintLine(
                canCache: tree.lineCanCachePaint(id) && boxes != nil && inlineBoxes.isEmpty && selection.isEmpty,
                generation: tree[line: id].paint.generation,
                decorations: inlineBoxes + selection + lineFocusRing(tree, id),
                inlineText: boxes.map({ lineInlineText(tree, id, $0) }) ?? []
            ))
        case .text:
            return .text(PaintText(
                string: isTextVisible(document.ref(id, in: tree)) ? tree.textString(id) : "",
                width: tree.textTextWidth(id),
                top: tree.textAbsoluteY(id),
                color: textColor(of: document.ref(id, in: tree))
            ))
        case .embed(let data):
            return .embed(makeEmbed(tree, id, data))
        }
    }

    private mutating func addMarker(of id: LayoutID, _ node: DOMRef, in tree: LayoutTree, to items: inout [DisplayOp]) {
        let style: ComputedStyle = node.style.computed
        guard ListMarkerPainter.hasMarker(style) else { return }
        let color: BrowserColor = usesForcedColors(node) ? BrowserColor(cssName: ForcedColor.canvasText) : style.text.color
        let number: Int = style.text.list.marker.text(for: 1) == nil ? 1 : document.numbering.number(of: node)
        ListMarkerPainter(tree: tree, item: id, color: color).emit(style.text, number: number, into: &items)
    }

    // Selectors 4 §8.2: a page must not learn which links were visited, so the color is not in the computed style.
    private func textColor(of node: DOMRef) -> BrowserColor {
        let owner: DOMRef = node.inheritedStyleOwner
        guard node.dom.element(owner.id)?.slots.isVisitedLink == true else { return owner.style.computed.text.color }
        return BrowserColor(cssName: usesForcedColors(owner) ? ForcedColor.visitedText : "purple")
    }

    private func isTextVisible(_ node: DOMRef) -> Bool {
        return node.inheritedStyleOwner.style.computed.text.isVisible
    }

    private func lineInlineText(
        _ tree: LayoutTree,
        _ id: LayoutID,
        _ boxes: [InlineBox]
    ) -> [PaintInlineText] {
        return boxes.filter({ isTextVisible(DOMRef(id: $0.dom, dom: document.dom)) }).map { box in
            let ref: DOMRef = DOMRef(id: box.dom, dom: document.dom)
            return PaintInlineText(
                string: tree.inlineText(box),
                font: box.text.font,
                color: textColor(of: ref),
                rect: Rect(
                    left: box.geometry.x,
                    top: tree.y(id) + box.geometry.y,
                    right: box.geometry.x + box.geometry.width,
                    bottom: tree.y(id) + box.geometry.y + box.text.font.linespace
                )
            )
        }
    }

    // MARK: - Embeds

    private mutating func makeEmbed(
        _ tree: LayoutTree,
        _ id: LayoutID,
        _ data: EmbedData
    ) -> PaintEmbed {
        let element: ElementRef? = document.ref(id, in: tree).element
        let isSkipping: Bool = document.dom.skipsContents(tree.domID(of: id))
        switch data {
        case .image(let image):
            return .image(PaintImage(
                image: isSkipping ? nil : element?.image,
                height: image.imageHeight
            ))
        case .input:
            return .input(PaintInput(
                text: isSkipping ? "" : inputText(element),
                toggle: element?.toggle,
                isChecked: element?.isChecked ?? false
            ))
        case .button:
            return .button
        case .iframe:
            return .iframe(makeIframe(tree, id, isSkipping ? nil : element))
        case .canvas:
            let context: CanvasRenderingContext2D? = element?.canvasContext
            return .canvas(PaintCanvas(
                image: isSkipping ? nil : context?.image(),
                revision: context?.revision ?? 0
            ))
        }
    }

    private func inputText(_ element: ElementRef?) -> String {
        guard let element else { return "" }
        if element.tag == "input" {
            let value: String = element.attributes["value"] ?? ""
            if element.attributes["type"] == "password" {
                return String(repeating: "*", count: value.count)
            }
            return value
        }
        if element.tag == "button", element.children.count == 1,
            let textNode = element.children[0].text
        {
            return textNode.text
        }
        return ""
    }

    private mutating func makeIframe(
        _ tree: LayoutTree,
        _ id: LayoutID,
        _ element: ElementRef?
    ) -> PaintIframe {
        let inner: Rect = tree.contentRect(id)
        guard let child: Frame = element?.frame, child.loaded, let doc = child.document else {
            return PaintIframe(frame: nil, inner: inner, scroll: 0, bar: nil)
        }
        var iframe: PaintIframe = PaintIframe(
            frame: nil,
            inner: inner,
            scroll: child.scroll,
            bar: iframeScrollbar(child, inner: inner)
        )
        iframe.frame = build(root: doc.rootID, tree: doc, frame: child, window: iframe.windowInside(window))
        return iframe
    }

    // MARK: - DOM-derived ops

    private func lineFocusRing(_ tree: LayoutTree, _ id: LayoutID) -> [DisplayOp] {
        var outlineRect: Rect? = nil
        var focused: DOMRef? = nil
        for child in tree.childrenIDs(of: id) {
            guard let ancestor: DOMRef = focusVisibleInlineAncestor(
                document.ref(child, in: tree),
                line: id,
                tree: tree
            ) else {
                continue
            }
            focused = ancestor
            let childRect: Rect = tree.selfRect(child)
            outlineRect = outlineRect?.union(childRect) ?? childRect
        }
        guard let rect: Rect = outlineRect, let focused else { return [] }
        if let outline: DisplayOp = DisplayOp.fromStyle(focused.style.computed, rect: rect) {
            return [outline]
        }
        let ring: (outer: String, inner: String) = focusRingColors(
            forcedColors: usesForcedColors(document.ref(id, in: tree))
        )
        return [
            .outline(rect: rect, color: BrowserColor(cssName: ring.outer), width: 4),
            .outline(rect: rect, color: BrowserColor(cssName: ring.inner), width: 2),
        ]
    }

    // MARK: - Inline boxes

    private func lineInlineBoxes(_ tree: LayoutTree, _ id: LayoutID, _ boxes: [InlineBox]?) -> [DisplayOp] {
        var areas: [NodeID: InlineArea] = [:]
        for fragment in tree[line: id].inlineBoxes.fragments {
            let rect: Rect = fragment.rect.translated(dx: tree.x(id), dy: tree.y(id))
            let node: DOMRef = DOMRef(id: fragment.dom, dom: document.dom)
            areas[fragment.dom] = InlineArea(rect: rect, depth: inlineDepth(node, line: id, tree: tree), fragment: fragment)
            coverBackgrounds(rect, from: node.flatParent, line: (id, tree), into: &areas)
        }
        if let boxes {
            for (index, box) in boxes.enumerated() {
                let rect: Rect = Rect(
                    left: box.geometry.x,
                    top: tree.y(id) + box.geometry.y,
                    right: max(box.geometry.x, box.geometry.x + box.geometry.width - tree.spaceAfter(childAt: index, in: id)),
                    bottom: tree.y(id) + box.geometry.y + box.text.font.linespace
                )
                coverBackgrounds(rect, from: DOMRef(id: box.dom, dom: document.dom).flatParent, line: (id, tree), into: &areas)
            }
        } else {
            let pieces: [LayoutID] = tree.childrenIDs(of: id)
            for (index, child) in pieces.enumerated() {
                var rect: Rect = tree.selfRect(child)
                if tree.isText(child) {
                    rect.right = max(rect.left, rect.right - tree.spaceAfter(childAt: index, in: id))
                }
                coverBackgrounds(rect, from: document.ref(child, in: tree).flatParent, line: (id, tree), into: &areas)
            }
        }
        guard !areas.isEmpty else { return [] }

        var ops: [DisplayOp] = []
        let zoom: CGFloat = tree.zoom(id)
        for (dom, area) in areas.sorted(by: { $0.value.depth < $1.value.depth }) {
            let style: ComputedStyle = DOMRef(id: dom, dom: document.dom).style.computed
            guard style.text.isVisible else { continue }
            if let color: BrowserColor = style.visual.background.color {
                ops.append(.rect(rect: area.rect, color: color))
            }
            guard let fragment: InlineBoxFragment = area.fragment else { continue }
            let border: EdgeInsets = style.box.decoration.border.usedWidths.scaled(by: zoom)
            BorderPainter(
                box: area.rect,
                border: style.box.decoration.border,
                widths: fragment.ownEdges(border, direction: style.text.direction)
            ).emit(into: &ops)
        }
        return ops
    }

    private func coverBackgrounds(
        _ rect: Rect,
        from start: DOMRef?,
        line: (id: LayoutID, tree: LayoutTree),
        into areas: inout [NodeID: InlineArea]
    ) {
        let block: NodeID = containingNode(of: line.id, in: line.tree)
        var current: DOMRef? = start
        while let ancestor = current, ancestor.id != block {
            let style: ComputedStyle = ancestor.style.computed
            guard style.layout.display == .inline else { return }
            if style.visual.background.color != nil, !style.box.hasInlineEdges {
                if let area: InlineArea = areas[ancestor.id] {
                    areas[ancestor.id] = InlineArea(rect: area.rect.union(rect), depth: area.depth, fragment: nil)
                } else {
                    let depth: Int = inlineDepth(ancestor, line: line.id, tree: line.tree)
                    areas[ancestor.id] = InlineArea(rect: rect, depth: depth, fragment: nil)
                }
            }
            current = ancestor.flatParent
        }
    }

    private func inlineDepth(_ node: DOMRef, line: LayoutID, tree: LayoutTree) -> Int {
        let block: NodeID = containingNode(of: line, in: tree)
        var depth: Int = 0
        var current: DOMRef? = node.flatParent
        while let ancestor = current, ancestor.id != block {
            depth += 1
            current = ancestor.flatParent
        }
        return depth
    }

    private func focusVisibleInlineAncestor(
        _ start: DOMRef,
        line: LayoutID,
        tree: LayoutTree
    ) -> DOMRef? {
        let block: NodeID = containingNode(of: line, in: tree)
        var current: DOMRef? = start.flatParent
        while let ancestor = current, ancestor.id != block {
            if ancestor.isFocusVisible { return ancestor }
            current = ancestor.flatParent
        }
        return nil
    }

    private func iframeScrollbar(_ frame: Frame, inner: Rect) -> DisplayOp? {
        guard let doc: LayoutTree = frame.document else { return nil }
        let contentWidth: CGFloat = inner.right - inner.left
        let contentHeight: CGFloat = inner.bottom - inner.top
        guard let bar: DisplayOp = scrollbarBarRect(
            ScrollbarGeometry(
                docHeight: doc.height(doc.rootID) + 2 * frame.pageMargin.height,
                contentHeight: contentHeight,
                contentWidth: contentWidth,
                scroll: frame.scroll
            ),
            forcedColors: frame.tab?.forcedColors ?? false
        ) else { return nil }
        guard case .rrect(let rect, let radii, let color) = bar else { return nil }
        return .rrect(
            rect: rect.translated(dx: inner.left, dy: inner.top),
            radii: radii,
            color: color
        )
    }
}

// MARK: - Placeholder

private func placeholder(id: LayoutID, dom: NodeID) -> PaintNode {
    return PaintNode(
        geometry: PaintGeometry(
            rect: Rect(left: 0, top: 0, right: 0, bottom: 0),
            frame: Rect(left: 0, top: 0, right: 0, bottom: 0),
            zoom: 1,
            border: .zero
        ),
        surface: PaintSurface(
            shared: .initial,
            font: inlineDefaultFont,
            effects: PaintEffects(style: nil, animatedTransform: false),
            state: PaintState(forcedColors: false, isFocusVisible: false, isFocused: false)
        ),
        content: .document,
        links: PaintLinks(id: id, dom: dom, parent: nil, children: [])
    )
}

// MARK: - InlineArea

private struct InlineArea {
    let rect: Rect
    let depth: Int
    let fragment: InlineBoxFragment?
}
