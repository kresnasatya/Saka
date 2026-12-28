import Foundation

// MARK: - FlexLayoutPass

extension LayoutTree {
    static let flexContainerProperties: [StyleProperty] = [.columnGap]
    static let flexItemProperties: [StyleProperty] = [.flexGrow, .flexShrink, .flexBasis, .overflow]

    func isFlexContainer(_ id: LayoutID) -> Bool {
        return isBlock(id) && !hasExtraNodes(id) && inputs.isFlexContainer(domID(of: id))
    }

    // CSS Flexbox 1 §9.2 and §9.4: the widths of all items first, then each item in its width.
    mutating func nextFlexItem(_ flex: inout OpenFlex) -> LayoutID? {
        if case .outOfFlow = flex.step {
            while let box: LayoutID = flex.popNext() {
                if leavesFlow(box) { return box }
            }
            let items: [LayoutID] = childrenIDs(of: flex.id).filter({ isItem($0) })
            placeFlexItems(items, in: flex.id)
            flex.start(.items(items))
        }
        return flex.popNext()
    }

    // CSS Flexbox 1 §9.4: a line is as tall as its tallest item.
    func flexContentHeight(_ id: LayoutID) -> CGFloat {
        return childrenIDs(of: id).filter({ isItem($0) }).reduce(0, { max($0, itemHeight($1)) })
    }

    // CSS Flexbox 1 §5.1: a row follows the direction of the text.
    private mutating func placeFlexItems(_ items: [LayoutID], in id: LayoutID) {
        let space: CGFloat = width(id)
        let style: ComputedStyle = domView(id).style.computed
        let gap: CGFloat = max(0, style.layout.items.gap.column?.resolved(available: space, zoom: zoom(id)) ?? 0)
        forgetChangedWidths(of: items)
        let line: [FlexLineItem] = items.map({ flexLineItem($0, in: id) })
        var start: CGFloat = 0
        for (index, width): (Int, CGFloat) in FlexLineSizer.widths(of: line, in: space, gap: gap).enumerated() {
            let outer: CGFloat = width + line[index].outside
            let left: CGFloat = style.text.direction == .rtl ? space - start - outer : start
            setItemCell(ItemCell(origin: Point(x: left, y: 0), width: outer, room: .flexed(in: space), stretchedHeight: nil), for: items[index])
            start += outer + gap
        }
    }

    // MARK: - Items

    private mutating func flexLineItem(_ item: LayoutID, in id: LayoutID) -> FlexLineItem {
        guard !hasExtraNodes(item) else {
            let widths: IntrinsicWidths = itemWidths(item, in: id)
            let limits: SizeLimits = SizeLimits(minimum: widths.minContent, maximum: .infinity)
            return FlexLineItem(base: widths.maxContent, limits: limits, outside: 0, factors: FlexStyle.initial.flexibility)
        }
        let style: ComputedStyle = domView(item).style.computed
        let space: SizeSpace = flexItemSpace(item, in: id)
        let factors: FlexStyle.Flexibility = style.layout.items.flex.flexibility
        var limits: SizeLimits = style.box.size.widthLimits(in: space)
        let written: CGFloat? = style.box.size.content(style.box.size.width, in: space)
        let base: CGFloat?
        switch factors.basis {
        case .length(let length): base = style.box.size.content(length, in: space)
        case .auto: base = written
        case .content: base = nil
        }
        let hasAutomaticMinimum: Bool = style.box.size.constraints.minimum.width == nil && !style.layout.overflow.scrolls
        let content: IntrinsicWidths = hasAutomaticMinimum || base == nil ? itemContentWidths(item, in: id) : .zero
        if hasAutomaticMinimum { limits.minimum = min(content.minContent, written ?? .infinity, limits.maximum) }
        let margin: CGFloat = style.box.spacing.margin.scaled(by: resolvedZoom(item)).horizontal
        return FlexLineItem(base: base ?? content.maxContent, limits: limits, outside: margin + space.edges, factors: factors)
    }

    private func flexItemSpace(_ item: LayoutID, in id: LayoutID) -> SizeSpace {
        let box: BoxStyle = domView(item).style.computed.box
        let zoom: CGFloat = resolvedZoom(item)
        let ownZoom: CGFloat = holdsReplacedElement(item) ? zoom * (box.zoom ?? 1) : zoom
        return SizeSpace(available: width(id), zoom: ownZoom, edges: box.paddingAndBorder.scaled(by: zoom).horizontal)
    }

    // CSS Flexbox 1 §4.5 and §9.2: what an item needs for its contents, whatever its own width says.
    private mutating func itemContentWidths(_ item: LayoutID, in id: LayoutID) -> IntrinsicWidths {
        let zoom: CGFloat = resolvedZoom(item)
        let available: CGFloat = width(id)
        if let known: MeasuredWidths = knownWidths(of: item, .content, zoom: zoom, available: available) { return known.widths }
        profiler.count("layout.flex.measured")
        let widths: IntrinsicWidths
        if holdsReplacedElement(item), let element: LayoutElementView = domView(item).element {
            let outer: CGFloat = embedLineWidth(element, available: ContainingSize(width: available, height: nil, rule: .natural), zoom: zoom)
            let content: CGFloat = max(0, outer - element.style.computed.box.paddingAndBorder.scaled(by: zoom).horizontal)
            widths = IntrinsicWidths(minContent: content, maxContent: content)
        } else {
            let indent: CGFloat = domView(item).element?.tag == "li" ? liIndent : 0
            widths = intrinsicWidths(of: domView(item), zoom: zoom, available: available).widened(by: indent)
        }
        self[block: item].sizing.widths = MeasuredWidths(kind: .content, zoom: zoom, available: available, widths: widths)
        return widths
    }

    // MARK: - Widths of a whole flex box

    // CSS Flexbox 1 §9.9.1 and §9.9.3: the items beside each other. An item that cannot grow is not wider
    // than its base size, and one that cannot shrink not narrower.
    func flexWidths(
        of node: LayoutDOMView,
        _ contents: [[LayoutDOMView]],
        measured: [IntrinsicWidths],
        zoom: CGFloat
    ) -> IntrinsicWidths {
        let gap: CGFloat = max(0, (node.style.computed.layout.items.gap.column?.px ?? 0) * zoom) * CGFloat(max(0, contents.count - 1))
        var total: IntrinsicWidths = IntrinsicWidths(minContent: gap, maxContent: gap)
        for (content, widths): ([LayoutDOMView], IntrinsicWidths) in zip(contents, measured) {
            let limits: SizeLimits = Self.isBox(content) ? flexContributionLimits(content[0], widths, zoom: zoom) : .none
            total.minContent += limits.clamp(widths.minContent)
            total.maxContent += limits.clamp(widths.maxContent)
        }
        return total
    }

    private func flexContributionLimits(_ node: LayoutDOMView, _ widths: IntrinsicWidths, zoom: CGFloat) -> SizeLimits {
        let style: ComputedStyle = node.style.computed
        let factors: FlexStyle.Flexibility = style.layout.items.flex.flexibility
        guard case .length(let basis) = factors.basis else { return .none }
        let ownZoom: CGFloat = zoom * (style.box.zoom ?? 1)
        let space: SizeSpace = SizeSpace(available: nil, zoom: ownZoom, edges: style.box.paddingAndBorder.scaled(by: ownZoom).horizontal)
        guard let content: CGFloat = style.box.size.content(basis, in: space) else { return .none }
        let base: CGFloat = style.box.size.widthLimits(in: space).clamp(content) + outsideWidth(node, zoom: zoom)
        let hasAutomaticMinimum: Bool = style.box.size.constraints.minimum.width == nil && style.box.size.width?.fixed == nil && !style.layout.overflow.scrolls
        let smallest: CGFloat = hasAutomaticMinimum ? widths.minContent : 0
        return SizeLimits(minimum: factors.shrink == 0 ? base : 0, maximum: factors.grow == 0 ? max(base, smallest) : .infinity)
    }
}
