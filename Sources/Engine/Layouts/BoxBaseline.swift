import Foundation

// MARK: - BoxBaseline

extension LayoutTree {
    // CSS 2.1 §10.8.1: the baseline of an inline-block is that of its last line box in the normal flow. As in other
    // browsers, a table in it does not count.
    func lastBaseline(of box: LayoutID) -> CGFloat? {
        switch domView(box).style.computed.layout.overflow {
        case .visible, .clip: break
        default: return nil
        }
        var pending: [LayoutID] = childrenIDs(of: box)
        while let id: LayoutID = pending.popLast() {
            if isLine(id) {
                if let baseline: CGFloat = lineBaseline(id) { return baseline }
            } else if isTableBox(id) {
                continue
            } else if placesOwnChildren(id) {
                if let baseline: CGFloat = firstBaseline(of: id) { return baseline }
            } else if isInFlow(id) {
                pending.append(contentsOf: childrenIDs(of: id))
            }
        }
        return nil
    }

    // CSS Box Alignment 3 §9.1: a flex box, a grid and a table have the baseline of one item. An item without a
    // line box stands there with its bottom edge.
    func firstBaseline(of box: LayoutID) -> CGFloat? {
        var bottom: CGFloat? = nil
        var pending: [LayoutID] = [box]
        while let id: LayoutID = pending.popLast() {
            if isLine(id) {
                if let baseline: CGFloat = lineBaseline(id) { return baseline }
            } else if isTableBox(id) {
                guard let row: FirstRow = firstRow(of: id) else { continue }
                guard let cell: LayoutID = row.cell else { return row.bottom }
                bottom = y(cell) + height(cell)
                pending = childrenIDs(of: cell).reversed()
            } else if placesOwnChildren(id) {
                guard let item: LayoutID = startmostItem(of: id) else { continue }
                bottom = selfRect(item).bottom
                pending = [item]
            } else if isInFlow(id) {
                pending.append(contentsOf: childrenIDs(of: id).reversed())
            }
        }
        return bottom
    }

    private func lineBaseline(_ id: LayoutID) -> CGFloat? {
        guard !childrenIDs(of: id).isEmpty || !self[line: id].content.boxes.isEmpty || !self[line: id].inlineBoxes.strut.isNone else { return nil }
        return y(id) + ascent(id)
    }

    private func isInFlow(_ id: LayoutID) -> Bool {
        return isBlock(id) && !isOutOfFlow(id) && blockFloating(id).side == .none
    }

    // MARK: - Items

    // CSS Flexbox 1 §8.5: the first item of the first line, counted from the top and in the direction of the text.
    private func startmostItem(of id: LayoutID) -> LayoutID? {
        let items: [LayoutID] = orderedChildren(of: id).filter({ isItem($0) })
        guard isFlexContainer(id), let first: LayoutID = items.first else { return items.first }
        let axes: FlexAxes = flexAxes(of: id)
        guard axes.main.isReversed || axes.cross.isReversed else { return first }
        var lines: [[LayoutID]] = [[first]]
        for (before, item): (LayoutID, LayoutID) in zip(items, items.dropFirst()) {
            let step: CGFloat = axes.isColumn ? y(item) - y(before) : x(item) - x(before)
            if axes.main.isMirrored ? step < 0 : step > 0 {
                lines[lines.count - 1].append(item)
            } else {
                lines.append([item])
            }
        }
        let line: [LayoutID] = axes.cross.isReversed ? lines[lines.count - 1] : lines[0]
        return axes.main.isReversed ? line.last : line.first
    }

    private struct FirstRow {
        var cell: LayoutID?
        var bottom: CGFloat
    }

    // CSS 2.1 §17.5.4: without a cell on the baseline, the row has it at the bottom of its lowest contents.
    private func firstRow(of table: LayoutID) -> FirstRow? {
        guard let structure: TableStructure = tableLayout(table)?.measure.structure else { return nil }
        let boxes: [NodeID: LayoutID] = tableBoxes(table)
        var found: FirstRow? = nil
        for cell: TableStructure.Cell in structure.cells where cell.area.rows.lowerBound == 0 {
            guard let box: LayoutID = boxes[cell.nodes[0]] else { continue }
            if tableVerticalAlign(cell, structure.rows[0]) == .baseline { return FirstRow(cell: box, bottom: 0) }
            found = FirstRow(cell: nil, bottom: max(found?.bottom ?? -.infinity, y(box) + blockContentHeight(box)))
        }
        return found
    }
}
