import Foundation

// MARK: - FlexLayoutPass

extension LayoutTree {
    static let flexContainerProperties: [StyleProperty] = [.flexDirection, .flexWrap, .rowGap, .columnGap, .justifyContent, .alignContent, .alignItems]
    static let flexItemProperties: [StyleProperty] = [.flexGrow, .flexShrink, .flexBasis, .order, .alignSelf, .overflow]

    func isFlexContainer(_ id: LayoutID) -> Bool {
        return isBlock(id) && !hasExtraNodes(id) && inputs.isFlexContainer(domID(of: id))
    }

    func flexAxes(of id: LayoutID) -> FlexAxes {
        return FlexAxes(domView(id).style.computed)
    }

    // CSS Flexbox 1 §5.4: "order" sorts the items for layout and for painting, and items with the same
    // value keep the order of the document.
    func orderedChildren(of id: LayoutID) -> [LayoutID] {
        let children: [LayoutID] = childrenIDs(of: id)
        guard children.count > 1, isFlexContainer(id), children.contains(where: { itemOrder($0) != 0 }) else { return children }
        return children.enumerated()
            .sorted(by: { (itemOrder($0.element), $0.offset) < (itemOrder($1.element), $1.offset) })
            .map({ $0.element })
    }

    private func itemOrder(_ id: LayoutID) -> Int {
        return hasExtraNodes(id) ? 0 : inputs.style(domID(of: id)).layout.items.flex.order
    }

    // CSS Flexbox 1 §9.2 to §9.6: the widths of all items first, then each item in its width, and the
    // places from top to bottom once the heights of the items are known.
    mutating func nextFlexItem(_ flex: inout OpenFlex) -> LayoutID? {
        let axes: FlexAxes = flexAxes(of: flex.id)
        if case .outOfFlow = flex.step {
            while let box: LayoutID = flex.popNext() {
                if leavesFlow(box) { return box }
            }
            let items: [LayoutID] = orderedChildren(of: flex.id).filter({ isItem($0) })
            flex.start(.items(axes.isColumn ? placeColumnItems(items, axes, in: flex.id) : placeRowItems(items, axes, in: flex.id)))
        }
        if case .items(let lines) = flex.step {
            let index: Int = flex.next
            if let item: LayoutID = flex.popNext() {
                stackItem(at: index, of: lines, axes, in: flex.id)
                return item
            }
            let height: CGFloat = axes.isColumn ? settleColumnItems(lines.items, axes, in: flex.id) : settleRowItems(lines, axes, in: flex.id)
            flex.start(.settling(lines.items, contentHeight: height))
        }
        return flex.popNext()
    }

    private mutating func stackItem(at index: Int, of lines: FlexLines, _ axes: FlexAxes, in id: LayoutID) {
        guard index > 0, isDirty(.width, at: lines.items[index]) else { return }
        if axes.isColumn {
            if !axes.wraps, !axes.main.isReversed { stackColumnItem(lines.items[index], below: lines.items[index - 1], in: id) }
        } else if axes.wraps, !axes.cross.isReversed {
            stackRowItem(at: index, of: lines, in: id)
        }
    }

    // MARK: - Along the row

    // CSS Flexbox 1 §9.3 and §9.7: the items are put into lines, and each line shares its own space.
    private mutating func placeRowItems(_ items: [LayoutID], _ axes: FlexAxes, in id: LayoutID) -> FlexLines {
        let content: FlexStyle.Content = domView(id).style.computed.layout.items.flex.content
        let space: FlexLineSpace = FlexLineSpace(length: width(id), gap: columnGap(of: id), alignment: content.justify, axis: axes.main)
        forgetChangedWidths(of: items)
        let line: [FlexLineItem] = items.map({ flexLineItem($0, in: id) })
        let ranges: [Range<Int>] = lineRanges(of: line, wraps: axes.wraps, in: space)
        for range: Range<Int> in ranges {
            let sizes: [CGFloat] = FlexLineSizer.sizes(of: Array(line[range]), in: space.length, gap: space.gap)
            let widths: [CGFloat] = zip(sizes, line[range]).map({ $0 + $1.outside })
            let starts: [CGFloat] = space.starts(of: widths, margins: items[range].map({ autoMargins(of: $0).horizontal }))
            for (index, item): (Int, LayoutID) in items[range].enumerated() {
                let old: ItemCell? = itemCell(item)
                setItemCell(ItemCell(
                    origin: Point(x: starts[index], y: old?.origin.y ?? 0),
                    width: widths[index],
                    room: .flexed(in: space.length),
                    height: holdsReplacedElement(item) ? .own : old?.height ?? .own
                ), for: item)
            }
        }
        return FlexLines(items: items, ranges: ranges)
    }

    func lineRanges(of line: [FlexLineItem], wraps: Bool, in space: FlexLineSpace) -> [Range<Int>] {
        guard wraps else { return line.isEmpty ? [] : [line.indices] }
        return FlexLines.ranges(of: line.map({ $0.limits.clamp($0.base) + $0.outside }), in: space.length, gap: space.gap)
    }

    func columnGap(of id: LayoutID) -> CGFloat {
        return max(0, domView(id).style.computed.layout.items.gap.column?.resolved(available: width(id), zoom: zoom(id)) ?? 0)
    }

    func rowGap(of id: LayoutID, height: CGFloat?) -> CGFloat {
        return max(0, domView(id).style.computed.layout.items.gap.row?.resolved(available: height ?? 0, zoom: zoom(id)) ?? 0)
    }

    // MARK: - Across the row

    private mutating func stackRowItem(at index: Int, of lines: FlexLines, in id: LayoutID) {
        let number: Int = lines.line(of: index)
        guard number > 0,
            var cell: ItemCell = itemCell(lines.items[index]),
            let above: ItemCell = itemCell(lines.items[index == lines.ranges[number].lowerBound ? lines.ranges[number - 1].lowerBound : index - 1])
        else { return }
        cell.origin.y = above.origin.y
        if index == lines.ranges[number].lowerBound {
            cell.origin.y += lineHeight(lines, lines.ranges[number - 1]) + rowGap(of: id, height: definiteHeight(id))
        }
        setItemCell(cell, for: lines.items[index])
    }

    private func lineHeight(_ lines: FlexLines, _ range: Range<Int>) -> CGFloat {
        return lines.items[range].reduce(0, { max($0, itemHeight($1)) })
    }

    // CSS Flexbox 1 §9.4 to §9.6: a line is as tall as its tallest item. In a box that cannot wrap, the
    // only line is as tall as the box.
    private mutating func settleRowItems(_ lines: FlexLines, _ axes: FlexAxes, in id: LayoutID) -> CGFloat {
        let heights: [CGFloat] = lines.ranges.map({ lineHeight(lines, $0) })
        let contentHeight: CGFloat = heights.reduce(rowGap(of: id, height: nil) * CGFloat(max(0, heights.count - 1)), +)
        let definite: CGFloat? = definiteHeight(id)
        let space: FlexLineSpace = FlexLineSpace(
            length: definite ?? heightLimits(id, zoom: zoom(id)).clamp(contentHeight),
            gap: rowGap(of: id, height: definite),
            alignment: domView(id).style.computed.layout.items.flex.content.align,
            axis: axes.cross
        )
        let spans: [AxisSpan] = axes.wraps ? space.lineSpans(of: heights) : [AxisSpan(start: 0, length: space.length)]
        for (range, span): (Range<Int>, AxisSpan) in zip(lines.ranges, spans) {
            for item: LayoutID in lines.items[range] { settleRowItem(item, span, space, in: id) }
        }
        return contentHeight
    }

    private mutating func settleRowItem(_ item: LayoutID, _ span: AxisSpan, _ space: FlexLineSpace, in id: LayoutID) {
        guard var cell: ItemCell = itemCell(item) else { return }
        let alignment: ItemAlignment = space.axis.aligned(usedAlignment(of: item, in: id))
        let margins: AutoMarginPair = space.axis.margins(autoMargins(of: item).vertical)
        let isStretched: Bool = alignment.fills && margins == .none && hasAutomaticHeight(item)
        let height: CGFloat = isStretched ? stretchedItemHeight(item, in: span.length) : itemHeight(item)
        let free: CGFloat = span.length - height
        let offset: CGFloat = margins == .none ? alignment.offset(in: free) : margins.startShare(of: max(0, free))
        cell.origin.y = space.axis.place(span.start + offset, height, in: space.length)
        cell.height = isStretched ? .stretched(span.length) : .own
        setItemCell(cell, for: item)
    }

    // CSS Flexbox 1 §9.4: the limits of an item count for its stretched height too.
    private func stretchedItemHeight(_ item: LayoutID, in height: CGFloat) -> CGFloat {
        guard !hasExtraNodes(item) else { return height }
        let space: SizeSpace = itemHeightSpace(item, available: nil)
        let outside: CGFloat = space.edges + domView(item).style.computed.box.spacing.margin.scaled(by: zoom(item)).vertical
        return domView(item).style.computed.box.size.heightLimits(in: space).clamp(max(0, height - outside)) + outside
    }

    func itemHeightSpace(_ item: LayoutID, available: CGFloat?) -> SizeSpace {
        let box: BoxStyle = domView(item).style.computed.box
        let zoom: CGFloat = zoom(item)
        let ownZoom: CGFloat = holdsReplacedElement(item) ? zoom * (box.zoom ?? 1) : zoom
        return SizeSpace(available: available, zoom: ownZoom, edges: box.paddingAndBorder.scaled(by: zoom).vertical)
    }

    // CSS Flexbox 1 §4.1: an absolute child stands where it would as the only item.
    func staticShares(in id: LayoutID, of box: LayoutID) -> (across: CGFloat, down: CGFloat) {
        let axes: FlexAxes = flexAxes(of: id)
        let justify: ContentAlignment = axes.main.aligned(axes.justified(domView(id).style.computed.layout.items.flex.content.justify))
        let main: CGFloat = axes.main.place(justify.spacing(of: 1, between: 1, isRightToLeft: axes.main.isMirrored).start, 0, in: 1)
        let cross: CGFloat = axes.cross.place(axes.cross.aligned(usedAlignment(of: box, in: id)).offset(in: 1), 0, in: 1)
        return axes.isColumn ? (across: cross, down: main) : (across: main, down: cross)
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
        case .zeroPercent: base = style.box.size.content(.px(0), in: space)
        case .auto: base = written
        case .content: base = nil
        }
        let hasAutomaticMinimum: Bool = style.box.size.constraints.minimum.width == nil && !style.layout.overflow.scrolls
        let content: IntrinsicWidths = hasAutomaticMinimum || base == nil ? itemContentWidths(item, in: id) : .zero
        if hasAutomaticMinimum { limits.minimum = min(content.minContent, written ?? .infinity, limits.maximum) }
        let margin: CGFloat = style.box.spacing.margin.scaled(by: resolvedZoom(item)).horizontal
        return FlexLineItem(base: base ?? content.maxContent, limits: limits, outside: margin + space.edges, factors: factors)
    }

    func flexItemSpace(_ item: LayoutID, in id: LayoutID) -> SizeSpace {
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
    // than its base size, and one that cannot shrink not narrower. A box that wraps can be as narrow as its widest item.
    func flexWidths(
        of node: LayoutDOMView,
        _ contents: [[LayoutDOMView]],
        measured: [IntrinsicWidths],
        zoom: CGFloat
    ) -> IntrinsicWidths {
        let gap: CGFloat = max(0, (node.style.computed.layout.items.gap.column?.px ?? 0) * zoom) * CGFloat(max(0, contents.count - 1))
        let wraps: Bool = FlexAxes(node.style.computed).wraps
        var total: IntrinsicWidths = IntrinsicWidths(minContent: wraps ? 0 : gap, maxContent: gap)
        for (content, widths): ([LayoutDOMView], IntrinsicWidths) in zip(contents, measured) {
            let limits: SizeLimits = Self.isBox(content) ? flexContributionLimits(content[0], widths, zoom: zoom) : .none
            let smallest: CGFloat = limits.clamp(widths.minContent)
            total.minContent = wraps ? max(total.minContent, smallest) : total.minContent + smallest
            total.maxContent += limits.clamp(widths.maxContent)
        }
        return total
    }

    private func flexContributionLimits(_ node: LayoutDOMView, _ widths: IntrinsicWidths, zoom: CGFloat) -> SizeLimits {
        let style: ComputedStyle = node.style.computed
        let factors: FlexStyle.Flexibility = style.layout.items.flex.flexibility
        let basis: Length
        switch factors.basis {
        case .length(let length): basis = length
        case .zeroPercent: basis = .px(0)
        case .auto, .content: return .none
        }
        let ownZoom: CGFloat = zoom * (style.box.zoom ?? 1)
        let space: SizeSpace = SizeSpace(available: nil, zoom: ownZoom, edges: style.box.paddingAndBorder.scaled(by: ownZoom).horizontal)
        guard let content: CGFloat = style.box.size.content(basis, in: space) else { return .none }
        let base: CGFloat = style.box.size.widthLimits(in: space).clamp(content) + outsideWidth(node, zoom: zoom)
        let hasAutomaticMinimum: Bool = style.box.size.constraints.minimum.width == nil && style.box.size.width?.fixed == nil && !style.layout.overflow.scrolls
        let smallest: CGFloat = hasAutomaticMinimum ? widths.minContent : 0
        return SizeLimits(minimum: factors.shrink == 0 ? base : 0, maximum: factors.grow == 0 ? max(base, smallest) : .infinity)
    }
}
