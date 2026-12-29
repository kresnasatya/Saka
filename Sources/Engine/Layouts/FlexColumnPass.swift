import Foundation

// MARK: - FlexColumnPass

extension LayoutTree {
    func isFlexColumn(_ id: LayoutID) -> Bool {
        return isFlexContainer(id) && inputs.isFlexColumn(domID(of: id))
    }

    // MARK: - Across the column

    // CSS Flexbox 1 §9.4: an item without a width is as wide as the column, or fits its content when it is aligned.
    mutating func placeColumnItems(_ items: [LayoutID], in id: LayoutID) {
        let space: CGFloat = width(id)
        let isRightToLeft: Bool = domView(id).style.computed.text.direction == .rtl
        forgetChangedWidths(of: items)
        for item: LayoutID in items {
            let alignment: ItemAlignment = usedAlignment(of: item, in: id)
            let fills: Bool = alignment.fills && autoMargins(of: item).horizontal == .none
            let used: CGFloat = columnItemWidth(item, fills: fills, in: id)
            let start: CGFloat = itemOffsetAcross(item, alignment, in: space - used, isRightToLeft: isRightToLeft)
            let old: ItemCell? = itemCell(item)
            setItemCell(ItemCell(
                origin: Point(x: isRightToLeft ? space - start - used : start, y: old?.origin.y ?? 0),
                width: used,
                room: .flexed(in: space),
                height: holdsReplacedElement(item) ? .own : old?.height ?? .own
            ), for: item)
        }
    }

    private mutating func columnItemWidth(_ item: LayoutID, fills: Bool, in id: LayoutID) -> CGFloat {
        guard holdsReplacedElement(item) else { return usedItemWidth(item, areaWidth: width(id), fills: fills, in: id) }
        let box: BoxStyle = domView(item).style.computed.box
        guard fills, box.size.width == nil else { return fittedItemWidth(item, areaWidth: width(id), in: id) }
        let space: SizeSpace = flexItemSpace(item, in: id)
        let outside: CGFloat = space.edges + box.spacing.margin.scaled(by: resolvedZoom(item)).horizontal
        return box.size.widthLimits(in: space).clamp(max(0, width(id) - outside)) + outside
    }

    // MARK: - Along the column

    mutating func stackColumnItem(_ item: LayoutID, below previous: LayoutID?, in id: LayoutID) {
        guard isDirty(.width, at: item), let previous: LayoutID, let above: ItemCell = itemCell(previous), var cell: ItemCell = itemCell(item) else { return }
        cell.origin.y = above.origin.y + height(previous) + outsideHeight(previous) + rowGap(of: id, height: definiteHeight(id))
        setItemCell(cell, for: item)
    }

    // CSS Flexbox 1 §9.2: the height without any sharing, in which a percentage counts as the content.
    func columnContentHeight(_ items: [LayoutID], in id: LayoutID) -> CGFloat {
        let gaps: CGFloat = rowGap(of: id, height: nil) * CGFloat(max(0, items.count - 1))
        return items.reduce(gaps, { (total: CGFloat, item: LayoutID) -> CGFloat in
            let line: FlexLineItem = columnLineItem(item, available: nil)
            return total + line.limits.clamp(line.base) + line.outside
        })
    }

    // CSS Flexbox 1 §9.7: the items share the height of the column, whatever height is written on them.
    mutating func settleColumnItems(_ items: [LayoutID], contentHeight: CGFloat, in id: LayoutID) {
        let definite: CGFloat? = definiteHeight(id)
        let line: [FlexLineItem] = items.map({ columnLineItem($0, available: definite) })
        let justify: ContentAlignment = domView(id).style.computed.layout.items.flex.content.justify
        let space: FlexLineSpace = FlexLineSpace(
            length: definite ?? heightLimits(id, zoom: zoom(id)).clamp(contentHeight),
            gap: rowGap(of: id, height: definite),
            justify: justify.isHorizontal ? .start : justify,
            isRightToLeft: false
        )
        let heights: [CGFloat] = zip(FlexLineSizer.sizes(of: line, in: space.length, gap: space.gap), line).map({ $0 + $1.outside })
        let starts: [CGFloat] = space.starts(of: heights, margins: items.map({ autoMargins(of: $0).vertical }))
        for (index, item): (Int, LayoutID) in items.enumerated() {
            guard var cell: ItemCell = itemCell(item) else { continue }
            cell.origin.y = starts[index]
            cell.height = abs(heights[index] - itemHeight(item)) < 0.01 ? .own : .flexed(heights[index])
            setItemCell(cell, for: item)
        }
    }

    private func rowGap(of id: LayoutID, height: CGFloat?) -> CGFloat {
        return max(0, domView(id).style.computed.layout.items.gap.row?.resolved(available: height ?? 0, zoom: zoom(id)) ?? 0)
    }

    // MARK: - Items

    // CSS Flexbox 1 §9.2 and §4.5. Saka takes the written height of a replaced element as its content.
    private func columnLineItem(_ item: LayoutID, available: CGFloat?) -> FlexLineItem {
        guard !hasExtraNodes(item) else {
            let content: CGFloat = blockContentHeight(item)
            return FlexLineItem(base: content, limits: SizeLimits(minimum: content, maximum: .infinity), outside: 0, factors: FlexStyle.initial.flexibility)
        }
        let style: ComputedStyle = domView(item).style.computed
        let size: BoxStyle.Size = style.box.size
        let zoom: CGFloat = zoom(item)
        let isReplaced: Bool = holdsReplacedElement(item)
        let edges: CGFloat = style.box.paddingAndBorder.scaled(by: zoom).vertical
        let outside: CGFloat = edges + style.box.spacing.margin.scaled(by: zoom).vertical
        let space: SizeSpace = SizeSpace(available: available, zoom: isReplaced ? zoom * (style.box.zoom ?? 1) : zoom, edges: edges)
        let factors: FlexStyle.Flexibility = style.layout.items.flex.flexibility
        let content: CGFloat = isReplaced ? max(0, itemHeight(item) - outside) : blockContentHeight(item)
        let written: CGFloat? = size.content(size.height, in: space)
        let base: CGFloat?
        switch factors.basis {
        case .length(let length): base = size.content(length, in: space)
        case .zeroPercent: base = available == nil ? nil : size.content(.px(0), in: space)
        case .auto: base = written
        case .content: base = nil
        }
        var limits: SizeLimits = size.heightLimits(in: space)
        if size.constraints.minimum.height == nil, !style.layout.overflow.scrolls {
            limits.minimum = min(content, written ?? .infinity, limits.maximum)
        }
        return FlexLineItem(base: base ?? content, limits: limits, outside: outside, factors: factors)
    }
}
