import Foundation

// MARK: - AbsoluteLayoutPass

extension LayoutTree {
    static let containingBlockProperties: Set<StyleProperty> = [.position, .display]
    static let absoluteHeightProperties: [StyleProperty] = [.top, .bottom, .marginTop, .marginBottom]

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
            if inputs.isPositioned(own) || inputs.hasTransform(own) { return block }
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
        markAgainstContainer(box)
        reindexDependencies(box)
        for embed: LayoutID in embedsInside(box) { reindexDependencies(embed) }
    }

    private mutating func markAgainstContainer(_ box: LayoutID) {
        for field: LayoutField in [.x, .y, .width, .height] { markField(field, at: box) }
        guard holdsReplacedElement(box) else { return }
        markField(.inlineContent, at: box)
        for embed: LayoutID in embedsInside(box) { markField(.width, at: embed) }
    }

    func embedsInside(_ box: LayoutID) -> [LayoutID] {
        guard holdsReplacedElement(box) else { return [] }
        return childrenIDs(of: box).filter({ isLine($0) }).flatMap({ childrenIDs(of: $0) }).filter({ isEmbed($0) })
    }

    mutating func setViewportHeight(_ height: CGFloat) {
        guard self[document: rootID].viewportHeight != height else { return }
        self[document: rootID].viewportHeight = height
        for box: LayoutID in self[document: rootID].absolutes.boxes(in: rootID) where contains(box) {
            markAgainstContainer(box)
        }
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
            return Rect(left: x(rootID) - margin, top: 0, right: x(rootID) + width(rootID) + margin, bottom: self[document: rootID].viewportHeight)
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
        let place: (across: StaticPlace, down: StaticPlace) = staticPlaces(of: id, zoom: zoom)
        let across: AbsoluteAxis = AbsoluteAxis(
            container: AxisSpan(start: box.left, length: boxWidth),
            start: insets.left?.resolved(available: boxWidth, zoom: zoom),
            end: insets.right?.resolved(available: boxWidth, zoom: zoom),
            staticPlace: place.across
        )
        let space: SizeSpace = widthSpace(style, border: borderValues(id), containing: boxWidth, zoom: zoom)
        let span: AxisSpan = across.placed(
            AbsoluteAxisBox(
                size: absoluteWidth(id, style: style, space: space),
                limits: style.box.size.widthLimits(in: space),
                outside: margin.horizontal + edges.horizontal,
                margins: .across(style.box.autoMargins.horizontal)
            ),
            fitting: { (available: CGFloat) -> CGFloat in
                let widths: IntrinsicWidths = intrinsicWidths(of: domView(id), zoom: zoom, available: available)
                return min(max(widths.minContent, available), widths.maxContent)
            }
        )
        let down: AxisSpan = verticalSpan(of: id, place: place.down, zoom: zoom)
        let indent: CGFloat = domView(id).element?.tag == "li" ? liIndent : 0
        return (
            zoom: zoom,
            x: span.start + margin.left + edges.left + indent,
            y: down.start + margin.top + edges.top,
            width: max(0, span.length - indent)
        )
    }

    // CSS 2.1 §10.6.4 and §10.6.5: as for the width, but a box with an auto height is as tall as its
    // contents. Saka starts with the last known height.
    private func verticalSpan(of id: LayoutID, place: StaticPlace, zoom: CGFloat) -> AxisSpan {
        let box: Rect = containingBox(of: id)
        let insets: Insets = inputs.style(domID(of: id)).layout.position.insets
        let spacing: BoxStyle.Spacing = domView(id).style.computed.box.spacing
        let natural: CGFloat = storedCGFloat(.height, at: id)
        let axis: AbsoluteAxis = AbsoluteAxis(
            container: AxisSpan(start: box.top, length: box.height),
            start: insets.top?.resolved(available: box.height, zoom: zoom),
            end: insets.bottom?.resolved(available: box.height, zoom: zoom),
            staticPlace: place
        )
        return axis.placed(
            AbsoluteAxisBox(
                size: specifiedHeight(id, zoom: zoom) ?? (holdsReplacedElement(id) ? natural : nil),
                limits: heightLimits(id, zoom: zoom),
                outside: spacing.margin.scaled(by: zoom).vertical + edgesInside(id, zoom: zoom).vertical,
                margins: .down(spacing.autoMargins.vertical)
            ),
            fitting: { (_: CGFloat) -> CGFloat in natural }
        )
    }

    func heightBetweenEdges(_ id: LayoutID) -> CGFloat? {
        let insets: Insets = inputs.style(domID(of: id)).layout.position.insets
        guard insets.top != nil, insets.bottom != nil, !holdsReplacedElement(id) else { return nil }
        return verticalSpan(of: id, place: staticPlaces(of: id, zoom: zoom(id)).down, zoom: zoom(id)).length
    }

    func usedAbsoluteMargin(_ id: LayoutID, _ side: AutoMargins) -> CGFloat {
        let area: Rect = containingBox(of: id)
        let own: Rect = selfRect(id)
        let insets: Insets = inputs.style(domID(of: id)).layout.position.insets
        let isAcross: Bool = side == .left || side == .right
        let length: CGFloat = isAcross ? area.right - area.left : area.height
        let edges: (start: Length?, end: Length?) = isAcross ? (insets.left, insets.right) : (insets.top, insets.bottom)
        guard let start: CGFloat = edges.start?.resolved(available: length, zoom: zoom(id)), let end: CGFloat = edges.end?.resolved(available: length, zoom: zoom(id)) else { return 0 }
        switch side {
        case .left: return own.left - area.left - start
        case .right: return area.right - end - own.right
        case .top: return own.top - area.top - start
        default: return area.bottom - end - own.bottom
        }
    }

    // CSS 2.1 §10.6.4: the bottom edge, auto margins and the alignment in a flex box need the height, which comes last.
    mutating func movesAfterItsHeight(_ box: LayoutID) -> Bool {
        guard contains(box), isOutOfFlow(box) else { return false }
        let insets: Insets = inputs.style(domID(of: box)).layout.position.insets
        let hasAutoMargin: Bool = domView(box).style.computed.box.spacing.autoMargins.vertical.start
        let zoom: CGFloat = zoom(box)
        let place: StaticPlace = staticPlaces(of: box, zoom: zoom).down
        guard insets.bottom != nil ? insets.top == nil || hasAutoMargin : insets.top == nil && place.share != 0 else { return false }
        let margin: CGFloat = domView(box).style.computed.box.spacing.margin.top * zoom
        let top: CGFloat = verticalSpan(of: box, place: place, zoom: zoom).start + margin + edgesInside(box, zoom: zoom).top
        guard abs(top - y(box)) > 0.01 else { return false }
        markField(.y, at: box)
        return true
    }

    // CSS 2.1 §10.3.8: the width of a replaced element does not follow from its edges.
    private func absoluteWidth(_ id: LayoutID, style: BlockStyle, space: SizeSpace) -> CGFloat? {
        if holdsReplacedElement(id), let tag: String = inputs.tag(domID(of: id)), LayoutInputs.styleSizedTags.contains(tag) || style.box.size.width == nil {
            let height: CGFloat = containingBox(of: id).height
            return domView(id).element.map({ embedLineWidth($0, available: ContainingSize(width: space.available ?? 0, height: height), zoom: space.zoom) })
        }
        return style.box.size.content(style.box.size.width, in: space)
    }

    private func staticPlaces(of id: LayoutID, zoom: CGFloat) -> (across: StaticPlace, down: StaticPlace) {
        let parent: LayoutID = parentID(of: id)!
        if isFlexContainer(parent) {
            let shares: (across: CGFloat, down: CGFloat) = staticShares(in: parent, of: id)
            return (
                across: StaticPlace(span: AxisSpan(start: x(parent), length: width(parent)), share: shares.across),
                down: StaticPlace(span: AxisSpan(start: y(parent), length: height(parent)), share: shares.down)
            )
        }
        let start: Point = self[document: rootID].floats.anchors[id]
            ?? Point(x: x(parent), y: blockPrevious(id).map({ flowBottom(of: $0, zoom: zoom) }) ?? y(parent))
        return (
            across: StaticPlace(span: AxisSpan(start: start.x, length: 0), share: 0),
            down: StaticPlace(span: AxisSpan(start: start.y, length: 0), share: 0)
        )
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
