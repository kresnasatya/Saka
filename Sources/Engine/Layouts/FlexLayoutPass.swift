import Foundation

// MARK: - FlexLayoutPass

extension LayoutTree {
    static let flexContainerProperties: [StyleProperty] = [.columnGap, .justifyContent, .alignItems]
    static let flexItemProperties: [StyleProperty] = [.flexGrow, .flexShrink, .flexBasis, .alignSelf, .overflow]

    func isFlexContainer(_ id: LayoutID) -> Bool {
        return isBlock(id) && !hasExtraNodes(id) && inputs.isFlexContainer(domID(of: id))
    }

    // CSS Flexbox 1 §9.2 to §9.6: the widths of all items first, then each item in its width, and the
    // places across the row once the tallest item is known.
    mutating func nextFlexItem(_ flex: inout OpenFlex) -> LayoutID? {
        if case .outOfFlow = flex.step {
            while let box: LayoutID = flex.popNext() {
                if leavesFlow(box) { return box }
            }
            let items: [LayoutID] = childrenIDs(of: flex.id).filter({ isItem($0) })
            placeFlexItems(items, in: flex.id)
            flex.start(.items(items))
        }
        if case .items(let items) = flex.step {
            if let item: LayoutID = flex.popNext() { return item }
            let height: CGFloat = items.reduce(0, { max($0, itemHeight($1)) })
            settleFlexItems(items, contentHeight: height, in: flex.id)
            flex.start(.settling(items, contentHeight: height))
        }
        return flex.popNext()
    }

    // MARK: - Along the row

    // CSS Flexbox 1 §5.1: a row follows the direction of the text.
    private mutating func placeFlexItems(_ items: [LayoutID], in id: LayoutID) {
        let space: CGFloat = width(id)
        let style: ComputedStyle = domView(id).style.computed
        let isRightToLeft: Bool = style.text.direction == .rtl
        let gap: CGFloat = max(0, style.layout.items.gap.column?.resolved(available: space, zoom: zoom(id)) ?? 0)
        forgetChangedWidths(of: items)
        let line: [FlexLineItem] = items.map({ flexLineItem($0, in: id) })
        let widths: [CGFloat] = zip(FlexLineSizer.widths(of: line, in: space, gap: gap), line).map({ $0 + $1.outside })
        let margins: [AutoMarginPair] = items.map({ (item: LayoutID) -> AutoMarginPair in
            let pair: AutoMarginPair = autoMargins(of: item).horizontal
            return isRightToLeft ? AutoMarginPair(start: pair.end, end: pair.start) : pair
        })
        let free: CGFloat = space - widths.reduce(gap * CGFloat(max(0, items.count - 1)), +)
        let marginShare: CGFloat = autoMarginShare(of: free, margins)
        let spacing: ContentSpacing = style.layout.items.flex.content.justify
            .spacing(of: marginShare > 0 ? 0 : free, between: items.count, isRightToLeft: isRightToLeft)
        var start: CGFloat = spacing.start
        for (index, item): (Int, LayoutID) in items.enumerated() {
            if margins[index].start { start += marginShare }
            let left: CGFloat = isRightToLeft ? space - start - widths[index] : start
            let old: ItemCell? = itemCell(item)
            setItemCell(ItemCell(
                origin: Point(x: left, y: old?.origin.y ?? 0),
                width: widths[index],
                room: .flexed(in: space),
                stretchedHeight: holdsReplacedElement(item) ? nil : old?.stretchedHeight
            ), for: item)
            start += widths[index] + gap + spacing.between
            if margins[index].end { start += marginShare }
        }
    }

    // CSS Flexbox 1 §9.5: auto margins share the free space equally.
    private func autoMarginShare(of free: CGFloat, _ margins: [AutoMarginPair]) -> CGFloat {
        let count: Int = margins.reduce(0, { $0 + ($1.start ? 1 : 0) + ($1.end ? 1 : 0) })
        return count > 0 ? max(0, free) / CGFloat(count) : 0
    }

    // MARK: - Across the row

    // CSS Flexbox 1 §9.4: a single line is as tall as its box, or as its tallest item within the limits of the box.
    private mutating func settleFlexItems(_ items: [LayoutID], contentHeight: CGFloat, in id: LayoutID) {
        let height: CGFloat = heightLimits(id, zoom: zoom(id)).clamp(specifiedHeight(id) ?? stretchedHeight(id) ?? contentHeight)
        for item: LayoutID in items {
            guard var cell: ItemCell = itemCell(item) else { continue }
            let alignment: ItemAlignment = usedAlignment(of: item, in: id)
            let margins: AutoMarginPair = autoMargins(of: item).vertical
            let free: CGFloat = height - itemHeight(item)
            cell.origin.y = margins == .none ? alignment.offset(in: free) : margins.startShare(of: max(0, free))
            cell.stretchedHeight = alignment.fills && margins == .none && hasAutomaticHeight(item) ? height : nil
            setItemCell(cell, for: item)
        }
    }

    // CSS Flexbox 1 §4.1: an absolute child stands where it would as the only item.
    func staticShares(in id: LayoutID, of box: LayoutID) -> (across: CGFloat, down: CGFloat) {
        let style: ComputedStyle = domView(id).style.computed
        let isRightToLeft: Bool = style.text.direction == .rtl
        let across: CGFloat = style.layout.items.flex.content.justify.spacing(of: 1, between: 1, isRightToLeft: isRightToLeft).start
        return (across: isRightToLeft ? 1 - across : across, down: usedAlignment(of: box, in: id).offset(in: 1))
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
