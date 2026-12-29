import Foundation

// MARK: - FlexColumnPass

extension LayoutTree {
    // MARK: - Across the column

    // CSS Flexbox 1 §9.4: an item without a width is as wide as the column, or fits its content when it
    // is aligned. In a box that wraps it fits its content until the columns are known.
    mutating func placeColumnItems(_ items: [LayoutID], _ axes: FlexAxes, in id: LayoutID) -> FlexLines {
        forgetChangedWidths(of: items)
        for item: LayoutID in items {
            if axes.wraps {
                measureColumnItem(item, in: id)
            } else {
                self[block: item].sizing.measured.height = nil
                placeColumnItem(item, across: AxisSpan(start: 0, length: width(id)), axes, in: id)
            }
        }
        return FlexLines(items: items, ranges: items.isEmpty ? [] : [items.indices])
    }

    private mutating func placeColumnItem(_ item: LayoutID, across span: AxisSpan, _ axes: FlexAxes, in id: LayoutID) {
        let alignment: ItemAlignment = axes.cross.aligned(usedAlignment(of: item, in: id))
        let fills: Bool = alignment.fills && autoMargins(of: item).horizontal == .none
        let used: CGFloat = columnItemWidth(item, filling: fills ? span.length : nil, in: id)
        let offset: CGFloat = itemOffsetAcross(item, alignment, in: span.length - used, isRightToLeft: axes.cross.isMirrored)
        let old: ItemCell? = itemCell(item)
        setItemCell(ItemCell(
            origin: Point(x: axes.cross.place(span.start + offset, used, in: width(id)), y: old?.origin.y ?? 0),
            width: used,
            room: .flexed(in: width(id)),
            height: holdsReplacedElement(item) ? .own : old?.height ?? .own
        ), for: item)
    }

    private mutating func columnItemWidth(_ item: LayoutID, filling length: CGFloat?, in id: LayoutID) -> CGFloat {
        let hasOwnWidth: Bool = !hasExtraNodes(item) && domView(item).style.computed.box.size.width != nil
        guard let length: CGFloat, !hasOwnWidth else {
            return holdsReplacedElement(item)
                ? fittedItemWidth(item, areaWidth: width(id), in: id)
                : usedItemWidth(item, areaWidth: width(id), fills: false, in: id)
        }
        guard !hasExtraNodes(item) else { return length }
        let box: BoxStyle = domView(item).style.computed.box
        let space: SizeSpace = flexItemSpace(item, in: id)
        let outside: CGFloat = space.edges + box.spacing.margin.scaled(by: resolvedZoom(item)).horizontal
        return box.size.widthLimits(in: space).clamp(max(0, length - outside)) + outside
    }

    // MARK: - Heights in the fitting width

    // CSS Flexbox 1 §9.2 to §9.4: the lines follow from the heights that the items have in the widths that
    // fit them. Saka keeps these heights, because the items are wider once the columns are known.
    private mutating func measureColumnItem(_ item: LayoutID, in id: LayoutID) {
        let used: CGFloat = columnItemWidth(item, filling: nil, in: id)
        let content: CGFloat = max(0, used - blockOutsideWidth(item, style: blockStyle(item), zoom: resolvedZoom(item)))
        if let known: MeasuredHeight = self[block: item].sizing.measured.height, known.height != nil, known.zoom == resolvedZoom(item), known.width == content,
            !holdsReplacedElement(item), itemCell(item) != nil, !changedContents(of: item)
        { return }
        self[block: item].sizing.measured.height = MeasuredHeight(zoom: resolvedZoom(item), width: content, height: nil)
        let old: ItemCell? = itemCell(item)
        setItemCell(ItemCell(
            origin: old?.origin ?? Point(x: 0, y: 0),
            width: used,
            room: .flexed(in: width(id)),
            height: holdsReplacedElement(item) ? .own : old?.height ?? .own
        ), for: item)
    }

    private mutating func keepMeasuredHeights(of items: [LayoutID]) {
        for item: LayoutID in items where self[block: item].sizing.measured.height?.height == nil {
            let found: CGFloat = laidOutContentHeight(item)
            self[block: item].sizing.measured.height?.height = found
        }
    }

    private func laidOutContentHeight(_ item: LayoutID) -> CGFloat {
        guard holdsReplacedElement(item) else { return blockContentHeight(item) }
        let margin: CGFloat = domView(item).style.computed.box.spacing.margin.scaled(by: zoom(item)).vertical
        return max(0, itemHeight(item) - itemHeightSpace(item, available: nil).edges - margin)
    }

    // MARK: - Along the column

    mutating func stackColumnItem(_ item: LayoutID, below previous: LayoutID, in id: LayoutID) {
        guard let above: ItemCell = itemCell(previous), var cell: ItemCell = itemCell(item) else { return }
        cell.origin.y = above.origin.y + height(previous) + outsideHeight(previous) + rowGap(of: id, height: definiteHeight(id))
        setItemCell(cell, for: item)
    }

    // CSS Flexbox 1 §9.2: the height without any sharing, in which a percentage counts as the content.
    private func columnContentHeight(_ items: [LayoutID], in id: LayoutID) -> CGFloat {
        let gaps: CGFloat = rowGap(of: id, height: nil) * CGFloat(max(0, items.count - 1))
        return items.reduce(gaps, { (total: CGFloat, item: LayoutID) -> CGFloat in
            let line: FlexLineItem = columnLineItem(item, available: nil)
            return total + line.limits.clamp(line.base) + line.outside
        })
    }

    // CSS Flexbox 1 §9.7: the items share the height of the column, whatever height is written on them.
    mutating func settleColumnItems(_ items: [LayoutID], _ axes: FlexAxes, in id: LayoutID) -> CGFloat {
        if axes.wraps { keepMeasuredHeights(of: items) }
        let contentHeight: CGFloat = columnContentHeight(items, in: id)
        let definite: CGFloat? = definiteHeight(id)
        let space: FlexLineSpace = FlexLineSpace(
            length: definite ?? heightLimits(id, zoom: zoom(id)).clamp(contentHeight),
            gap: rowGap(of: id, height: definite),
            alignment: axes.justified(domView(id).style.computed.layout.items.flex.content.justify),
            axis: axes.main
        )
        let line: [FlexLineItem] = items.map({ columnLineItem($0, available: definite) })
        let ranges: [Range<Int>] = lineRanges(of: line, wraps: axes.wraps, in: space)
        if axes.wraps { spreadColumns(FlexLines(items: items, ranges: ranges), axes, in: id) }
        for range: Range<Int> in ranges {
            let sizes: [CGFloat] = FlexLineSizer.sizes(of: Array(line[range]), in: space.length, gap: space.gap)
            let heights: [CGFloat] = zip(sizes, line[range]).map({ $0 + $1.outside })
            let starts: [CGFloat] = space.starts(of: heights, margins: items[range].map({ autoMargins(of: $0).vertical }))
            for (index, item): (Int, LayoutID) in items[range].enumerated() {
                guard var cell: ItemCell = itemCell(item) else { continue }
                let keepsHeight: Bool = !axes.wraps && abs(heights[index] - itemHeight(item)) < 0.01
                cell.origin.y = starts[index]
                cell.height = keepsHeight ? .own : .flexed(heights[index])
                setItemCell(cell, for: item)
            }
        }
        return contentHeight
    }

    // CSS Flexbox 1 §9.4 and §9.6: each column is as wide as its widest item, and stretches the others.
    private mutating func spreadColumns(_ lines: FlexLines, _ axes: FlexAxes, in id: LayoutID) {
        let widths: [CGFloat] = lines.ranges.map({ (range: Range<Int>) -> CGFloat in
            lines.items[range].reduce(0, { max($0, columnItemWidth($1, filling: nil, in: id)) })
        })
        let space: FlexLineSpace = FlexLineSpace(
            length: width(id),
            gap: columnGap(of: id),
            alignment: domView(id).style.computed.layout.items.flex.content.align,
            axis: axes.cross
        )
        for (range, span): (Range<Int>, AxisSpan) in zip(lines.ranges, space.lineSpans(of: widths)) {
            for item: LayoutID in lines.items[range] { placeColumnItem(item, across: span, axes, in: id) }
        }
    }

    // MARK: - Items

    // CSS Flexbox 1 §9.2 and §4.5. Saka takes the written height of a replaced element as its content.
    private func columnLineItem(_ item: LayoutID, available: CGFloat?) -> FlexLineItem {
        let content: CGFloat = self[block: item].sizing.measured.height?.height ?? laidOutContentHeight(item)
        guard !hasExtraNodes(item) else {
            return FlexLineItem(base: content, limits: SizeLimits(minimum: content, maximum: .infinity), outside: 0, factors: FlexStyle.initial.flexibility)
        }
        let style: ComputedStyle = domView(item).style.computed
        let size: BoxStyle.Size = style.box.size
        let space: SizeSpace = itemHeightSpace(item, available: available)
        let outside: CGFloat = space.edges + style.box.spacing.margin.scaled(by: zoom(item)).vertical
        let factors: FlexStyle.Flexibility = style.layout.items.flex.flexibility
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
