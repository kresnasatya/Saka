import Foundation

// MARK: - AbsoluteLayoutPass

extension LayoutTree {
    static let containingBlockProperties: Set<StyleProperty> = [.position, .display]

    func absoluteContainer(of box: LayoutID) -> LayoutID? {
        return self[document: rootID].absolutes.container(of: box)
    }

    // CSS 2.1 §10.1: the nearest box around it with a position other than "static", or the page.
    // Saka takes the block around a positioned inline box.
    private func containingBlock(of box: LayoutID) -> LayoutID {
        var node: NodeID? = inputs.parent(domID(of: box))
        var current: LayoutID? = parentID(of: box)
        while let block: LayoutID = current, isBlock(block) {
            current = parentID(of: block)
            guard !hasExtraNodes(block) else { continue }
            let own: NodeID = domID(of: block)
            while let inner: NodeID = node, inner != own {
                if inputs.isPositioned(inner) { return block }
                node = inputs.parent(inner)
            }
            if inputs.isPositioned(own) { return block }
            node = inputs.parent(own)
        }
        return rootID
    }

    // MARK: - Registry

    mutating func noteAbsoluteBox(_ box: LayoutID) {
        if self[document: rootID].floats.boxes[box] != nil { recordFloatBox(box) }
        let container: LayoutID = containingBlock(of: box)
        let old: LayoutID? = absoluteContainer(of: box)
        guard old != container else { return }
        self[document: rootID].absolutes.set(container, for: box)
        if old == nil { restartFloats(around: box) }
        for field: LayoutField in [.x, .y, .width] { markField(field, at: box) }
        reindexDependencies(box)
    }

    mutating func refreshContainingBlocks() {
        guard !self[document: rootID].absolutes.isEmpty,
            inputs.styleChanges.values.contains(where: { !$0.isDisjoint(with: Self.containingBlockProperties) })
        else { return }
        for box: LayoutID in self[document: rootID].absolutes.all {
            guard contains(box), inputs.input(domID(of: box)) != nil, isOutOfFlow(box) else {
                self[document: rootID].absolutes.set(nil, for: box)
                if contains(box) { restartFloats(around: box) }
                continue
            }
            noteAbsoluteBox(box)
        }
    }

    mutating func forgetAbsoluteBoxes(inside dropped: [LayoutID]) {
        guard !self[document: rootID].absolutes.isEmpty else { return }
        let roots: Set<LayoutID> = Set(dropped)
        for box: LayoutID in self[document: rootID].absolutes.all where !contains(box) || isInside(box, roots) {
            self[document: rootID].absolutes.set(nil, for: box)
        }
    }

    // MARK: - Placement

    // CSS 2.1 §10.1: the containing block is the padding box, or the window at the top of the page.
    func containingBox(of box: LayoutID) -> Rect {
        guard let container: LayoutID = absoluteContainer(of: box), container != rootID else {
            let margin: CGFloat = HSTEP * zoom(rootID)
            return Rect(left: x(rootID) - margin, top: 0, right: x(rootID) + width(rootID) + margin, bottom: 0)
        }
        return selfRect(container).inset(by: borderWidths(container))
    }

    func absoluteFrame(_ id: LayoutID, style: BlockStyle) -> (zoom: CGFloat, x: CGFloat, y: CGFloat, width: CGFloat) {
        let zoom: CGFloat = resolvedZoom(id)
        let box: Rect = containingBox(of: id)
        let boxWidth: CGFloat = box.right - box.left
        let insets: Insets = inputs.style(domID(of: id)).layout.position.insets
        let margin: EdgeInsets = style.box.margin.scaled(by: zoom)
        let edges: EdgeInsets = style.box.padding.scaled(by: zoom) + borderValues(id).scaled(by: zoom)
        let origin: Point = staticPosition(of: id, zoom: zoom)
        let across: AbsoluteAxis = AbsoluteAxis(
            container: AxisSpan(start: box.left, length: boxWidth),
            start: insets.left?.resolved(available: boxWidth, zoom: zoom),
            end: insets.right?.resolved(available: boxWidth, zoom: zoom),
            staticStart: origin.x
        )
        let span: AxisSpan = across.placed(
            size: absoluteWidth(id, style: style, containing: boxWidth, zoom: zoom),
            outside: margin.horizontal + edges.horizontal,
            fitting: { (available: CGFloat) -> CGFloat in
                let widths: IntrinsicWidths = intrinsicWidths(of: domView(id), zoom: zoom, available: available)
                return min(max(widths.minContent, available), widths.maxContent)
            }
        )
        let top: CGFloat = verticalInset(insets.top, of: id, height: box.bottom - box.top, zoom: zoom).map({ box.top + $0 }) ?? origin.y
        let indent: CGFloat = domView(id).element?.tag == "li" ? liIndent : 0
        return (
            zoom: zoom,
            x: span.start + margin.left + edges.left + indent,
            y: top + margin.top + edges.top,
            width: max(0, span.length - indent)
        )
    }

    private func verticalInset(_ inset: Length?, of id: LayoutID, height: CGFloat, zoom: CGFloat) -> CGFloat? {
        guard let inset: Length, inset.percent == 0 || absoluteContainer(of: id) != rootID else { return nil }
        return inset.resolved(available: height, zoom: zoom)
    }

    // CSS 2.1 §10.3.8: the width of a replaced element does not follow from its edges.
    private func absoluteWidth(_ id: LayoutID, style: BlockStyle, containing: CGFloat, zoom: CGFloat) -> CGFloat? {
        if holdsReplacedElement(id), let tag: String = inputs.tag(domID(of: id)), LayoutInputs.styleSizedTags.contains(tag) {
            return intrinsicWidths(of: domView(id), zoom: zoom, available: containing).maxContent
        }
        guard let width: Length = style.box.size.width else { return nil }
        let edges: EdgeInsets = style.box.padding.scaled(by: zoom) + borderValues(id).scaled(by: zoom)
        return style.box.size.boxSizing.contentSize(
            specified: max(0, width.resolved(available: containing, zoom: zoom)),
            paddingAndBorder: edges.horizontal
        )
    }

    private func staticPosition(of id: LayoutID, zoom: CGFloat) -> Point {
        if let anchor: Point = self[document: rootID].floats.anchors[id] { return anchor }
        let parent: LayoutID = parentID(of: id)!
        return Point(x: x(parent), y: blockPrevious(id).map({ flowBottom(of: $0, zoom: zoom) }) ?? y(parent))
    }

    // MARK: - Afterwards

    mutating func finishAbsoluteBoxes(_ open: OpenAbsolutes) {
        for box: LayoutID in open.boxes where contains(box) {
            var current: LayoutID? = parentID(of: box)
            while let block: LayoutID = current, block != open.container {
                setDirtyDescendants(false, at: block)
                if isBlock(block) { recordInk(block) }
                current = parentID(of: block)
            }
        }
        setDirtyDescendants(false, at: open.container)
        if isBlock(open.container) { recordInk(open.container) }
    }

    // MARK: - Dependencies

    func containingBoxKeys(of id: LayoutID, along fields: [LayoutField]) -> [FieldKey] {
        guard isOutOfFlow(id), let container: LayoutID = absoluteContainer(of: id) else { return [] }
        guard container != rootID else { return [.layout(rootID, .width), .layout(rootID, .zoom)] }
        return fields.map({ .layout(container, $0) }) + LayoutInputTable.boxEdgeKeys(domID(of: container))
    }
}
