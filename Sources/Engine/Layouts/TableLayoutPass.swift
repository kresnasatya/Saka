import Foundation

// MARK: - TableLayoutPass

extension LayoutTree {
    static let tableProperties: [StyleProperty] = [.borderSpacing, .borderCollapse, .tableLayout, .verticalAlign, .width, .boxSizing, .display]

    func tableLayout(_ id: LayoutID) -> TableLayout? {
        return self[block: id].sizing.table?.value
    }

    mutating func setTableLayout(_ layout: TableLayout, of id: LayoutID) {
        self[block: id].sizing.table = SharedTableLayout(layout)
    }

    // CSS 2.1 §17.5: the columns first, then the cells in them, then the rows from the heights of the cells.
    mutating func nextTableItem(_ open: inout OpenTable) -> LayoutID? {
        if case .outOfFlow(let boxes) = open.step {
            while let box: LayoutID = open.pop(from: boxes) {
                if leavesFlow(box) { return box }
            }
            if open.id == open.root { startTable(open.id) }
            open.start(.measuring(childrenIDs(of: open.id).filter({ isItem($0) })))
        }
        if case .measuring(let boxes) = open.step {
            if let box: LayoutID = nextTablePart(&open, boxes) { return box }
            guard open.id == open.root else { return nil }
            settleTable(open.id)
            open.start(.settling(boxes))
        }
        guard case .settling(let boxes) = open.step else { return nil }
        return nextTablePart(&open, boxes)
    }

    private mutating func nextTablePart(_ open: inout OpenTable, _ boxes: [LayoutID]) -> LayoutID? {
        guard let table: TableLayout = tableLayout(open.root) else { return nil }
        while let box: LayoutID = open.pop(from: boxes) {
            guard let cell: ItemCell = table.cells[domID(of: box)] else { continue }
            setItemCell(table.rows == nil ? provisional(cell, for: box) : cell, for: box)
            if blockLayoutNeeded(box) { return box }
        }
        return nil
    }

    // The rows are not known yet, so a box stays where it was, or goes below the box before it.
    private func provisional(_ cell: ItemCell, for box: LayoutID) -> ItemCell {
        var cell: ItemCell = cell
        if let old: ItemCell = itemCell(box) {
            cell.origin.y = old.origin.y
            cell.height = old.height
        } else if isTableStacked(box), let before: LayoutID = previousID(of: box), isBlock(before), let above: ItemCell = itemCell(before) {
            cell.origin.y += above.origin.y + blockContentHeight(before) + outsideHeight(before)
        }
        return cell
    }

    private func isTableStacked(_ box: LayoutID) -> Bool {
        guard !hasExtraNodes(box), case .tablePart(let part) = inputs.style(domID(of: box)).layout.display else { return false }
        return part != .cell
    }

    func tableContentHeight(_ open: OpenTable) -> CGFloat {
        if open.id == open.root, let table: TableLayout = tableLayout(open.id), let rows: TableTracks = table.rows {
            guard stretchedHeight(open.id) != nil else { return captionsHeight(open.id) + rows.extent }
            // CSS 2.1 §17.5.3: a table is at least as tall as its rows need. Saka keeps that height apart from a stretched one.
            return captionsHeight(open.id) + tableRowTracks(open.id, table.measure.structure, boxes: tableBoxes(open.id), stretched: nil).extent
        }
        return childrenIDs(of: open.id).filter({ isItem($0) }).reduce(0, { (height: CGFloat, box: LayoutID) -> CGFloat in
            let top: CGFloat = isTableStacked(box) ? itemCell(box)?.origin.y ?? 0 : 0
            return max(height, top + tableNaturalHeight(box))
        })
    }

    // MARK: - Columns

    private mutating func startTable(_ id: LayoutID) {
        let zoom: CGFloat = zoom(id)
        var layout: TableLayout
        if let known: TableLayout = tableLayout(id), known.measure.isFresh {
            layout = known
        } else {
            measureTable(id, zoom: zoom, available: width(id))
            layout = tableLayout(id)!
        }
        layout.measure.isFresh = false
        layout.columns = tableColumnTracks(layout.measure, of: domID(of: id), zoom: zoom, width: width(id))
        layout.rows = nil
        layout.cells = tableCells(id, layout, boxes: [:])
        setTableLayout(layout, of: id)
        let boxes: [NodeID: LayoutID] = tableBoxes(id)
        for (node, box): (NodeID, LayoutID) in boxes where itemCell(box) != nil {
            if let cell: ItemCell = layout.cells[node] { setItemCell(provisional(cell, for: box), for: box) }
        }
    }

    // MARK: - Rows

    private mutating func settleTable(_ id: LayoutID) {
        guard var layout: TableLayout = tableLayout(id) else { return }
        let boxes: [NodeID: LayoutID] = tableBoxes(id)
        layout.rows = tableRowTracks(id, layout.measure.structure, boxes: boxes, stretched: stretchedHeight(id))
        layout.cells = tableCells(id, layout, boxes: boxes)
        setTableLayout(layout, of: id)
        for (node, box): (NodeID, LayoutID) in boxes {
            if let cell: ItemCell = layout.cells[node] { setItemCell(cell, for: box) }
        }
    }

    // CSS 2.1 §17.5.3 leaves open which rows grow. In Saka the last row grows for a cell across rows, and the ones without a height for the table, but not those of its header or footer.
    private func tableRowTracks(_ id: LayoutID, _ structure: TableStructure, boxes: [NodeID: LayoutID], stretched: CGFloat?) -> TableTracks {
        let zoom: CGFloat = zoom(id)
        let gaps: [CGFloat] = tableRowGaps(structure, of: domID(of: id), zoom: zoom)
        let borders: [EdgeInsets] = structure.rows.map({ tableBorder($0.node, zoom: zoom) })
        var heights: [CGFloat] = structure.rows.indices.map({ (index: Int) -> CGFloat in
            return writtenTableHeight(structure.rows[index].node, zoom: zoom) + borders[index].vertical
        })
        var open: Set<Int> = Set(structure.rows.indices.filter({ writtenTableHeight(structure.rows[$0].node, zoom: zoom) == 0 }))
        let body: Set<Int> = open.filter({ !isHeaderOrFooter(structure.rows[$0]) })
        if structure.rows.contains(where: { !isHeaderOrFooter($0) }) { open = body }
        var spanning: [(rows: Range<Int>, height: CGFloat)] = []
        for cell: TableStructure.Cell in structure.cells {
            guard let box: LayoutID = boxes[cell.nodes[0]] else { continue }
            let rows: Range<Int> = cell.area.rows
            let height: CGFloat = tableNaturalHeight(box) + borders[rows.lowerBound].top + borders[rows.upperBound - 1].bottom
            if rows.count == 1 {
                if !hasExtraNodes(box), writtenTableHeight(domID(of: box), zoom: zoom) > 0 { open.remove(rows.lowerBound) }
                heights[rows.lowerBound] = max(heights[rows.lowerBound], height)
            } else {
                spanning.append((rows: rows, height: height))
            }
        }
        for span: (rows: Range<Int>, height: CGFloat) in spanning.sorted(by: { $0.rows.count < $1.rows.count }) {
            let between: CGFloat = gaps[(span.rows.lowerBound + 1)..<span.rows.upperBound].reduce(0, +)
            heights[span.rows.upperBound - 1] += max(0, span.height - between - heights[span.rows].reduce(0, +))
        }
        let natural: TableTracks = TableTracks(sizes: heights, gaps: gaps)
        let whole: CGFloat = usedTableHeight(id, content: captionsHeight(id) + natural.extent, stretched: stretched) - captionsHeight(id)
        heights.share(whole - natural.extent, over: open.isEmpty ? Array(heights.indices) : open.sorted(), by: Array(repeating: 0, count: heights.count))
        return TableTracks(sizes: heights, gaps: gaps)
    }

    private func isHeaderOrFooter(_ row: TableStructure.Row) -> Bool {
        guard let group: NodeID = row.group else { return false }
        let display: LayoutStyle.Display = inputs.style(group).layout.display
        return display == .tablePart(.header) || display == .tablePart(.footer)
    }

    // CSS 2.1 §17.5.3: the height of a table is the smallest height it gets.
    private func usedTableHeight(_ id: LayoutID, content: CGFloat, stretched: CGFloat?) -> CGFloat {
        let zoom: CGFloat = zoom(id)
        let written: CGFloat = writtenTableHeight(domID(of: id), zoom: zoom)
        return heightLimits(id, zoom: zoom).clamp(max(content, stretched ?? written))
    }

    private func writtenTableHeight(_ node: NodeID?, zoom: CGFloat) -> CGFloat {
        guard let node: NodeID, let height: CGFloat = inputs.style(node).box.size.height?.fixed else { return 0 }
        let box: BoxStyle = inputs.style(node).box
        return box.size.boxSizing.contentSize(specified: height * zoom, paddingAndBorder: box.paddingAndBorder.scaled(by: zoom).vertical)
    }

    private func tableNaturalHeight(_ box: LayoutID) -> CGFloat {
        guard !hasExtraNodes(box) else { return blockContentHeight(box) }
        return max(blockContentHeight(box), writtenTableHeight(domID(of: box), zoom: zoom(box))) + outsideHeight(box)
    }

    private func captionsHeight(_ id: LayoutID) -> CGFloat {
        return childrenIDs(of: id).reduce(0, { $0 + (isTableCaption($1) ? itemHeight($1) : 0) })
    }

    private func isTableCaption(_ box: LayoutID) -> Bool {
        return !hasExtraNodes(box) && inputs.style(domID(of: box)).layout.display == .tablePart(.caption) && isItem(box)
    }

    // MARK: - Places

    // Every place is counted from the content edge of the box around it.
    private func tableCells(_ id: LayoutID, _ layout: TableLayout, boxes: [NodeID: LayoutID]) -> [NodeID: ItemCell] {
        let structure: TableStructure = layout.measure.structure
        let zoom: CGFloat = zoom(id)
        let isRightToLeft: Bool = inputs.style(domID(of: id)).text.direction == .rtl
        var cells: [NodeID: ItemCell] = [:]
        var top: CGFloat = 0
        for caption: NodeID in structure.captions {
            cells[caption] = ItemCell(origin: Point(x: 0, y: top), width: width(id), room: .area(width(id)), height: .own)
            top += boxes[caption].map({ itemHeight($0) }) ?? 0
        }
        func across(_ columns: Range<Int>) -> (start: CGFloat, length: CGFloat) {
            let start: CGFloat = layout.columns.start(of: columns)
            let length: CGFloat = layout.columns.length(of: columns)
            return (isRightToLeft ? layout.columns.extent - start - length : start, length)
        }
        func down(_ rows: Range<Int>) -> (start: CGFloat, length: CGFloat) {
            guard let tracks: TableTracks = layout.rows else { return (0, 0) }
            return (top + tracks.start(of: rows), tracks.length(of: rows))
        }
        func place(_ frame: Rect, in origin: Point, inset: CGFloat = 0) -> ItemCell {
            let width: CGFloat = frame.right - frame.left
            let height: ItemCell.Height = layout.rows == nil ? .own : .cell(frame.bottom - frame.top, inset: inset)
            return ItemCell(origin: Point(x: frame.left - origin.x, y: frame.top - origin.y), width: width, room: .area(width), height: height)
        }
        let whole: (start: CGFloat, length: CGFloat) = across(0..<structure.columnCount)
        var groups: [NodeID: Point] = [:]
        var rows: [Point] = []
        for (index, row): (Int, TableStructure.Row) in structure.rows.enumerated() {
            var origin: Point = Point(x: 0, y: 0)
            if let group: NodeID = row.group {
                if groups[group] == nil {
                    let last: Int = structure.rows.lastIndex(where: { $0.group == group }) ?? index
                    let border: EdgeInsets = tableBorder(group, zoom: zoom)
                    let span: (start: CGFloat, length: CGFloat) = down(index..<(last + 1))
                    let frame: Rect = Rect(left: whole.start, top: span.start - border.top, right: whole.start + whole.length, bottom: span.start + span.length + border.bottom)
                    cells[group] = place(frame, in: origin)
                    groups[group] = Point(x: frame.left + border.left, y: frame.top + border.top)
                }
                origin = groups[group] ?? origin
            }
            if let node: NodeID = row.node {
                let border: EdgeInsets = tableBorder(node, zoom: zoom)
                let found: (start: CGFloat, length: CGFloat) = down(index..<(index + 1))
                let frame: Rect = Rect(left: whole.start, top: found.start, right: whole.start + whole.length, bottom: found.start + found.length)
                cells[node] = place(frame, in: origin)
                origin = Point(x: frame.left + border.left, y: frame.top + border.top)
            }
            rows.append(origin)
        }
        for cell: TableStructure.Cell in structure.cells {
            let area: GridArea = cell.area
            let columns: (start: CGFloat, length: CGFloat) = across(area.columns)
            let found: (start: CGFloat, length: CGFloat) = down(area.rows)
            let above: CGFloat = tableBorder(structure.rows[area.rows.lowerBound].node, zoom: zoom).top
            let below: CGFloat = tableBorder(structure.rows[area.rows.upperBound - 1].node, zoom: zoom).bottom
            let frame: Rect = Rect(left: columns.start, top: found.start + above, right: columns.start + columns.length, bottom: found.start + found.length - below)
            let free: CGFloat = boxes[cell.nodes[0]].map({ max(0, frame.bottom - frame.top - tableNaturalContentHeight($0)) }) ?? 0
            cells[cell.nodes[0]] = place(frame, in: rows[area.rows.lowerBound], inset: free * tableAlignment(cell, structure.rows[area.rows.lowerBound]))
        }
        return cells
    }

    private func tableNaturalContentHeight(_ box: LayoutID) -> CGFloat {
        return blockContentHeight(box) + (hasExtraNodes(box) ? 0 : outsideHeight(box))
    }

    // CSS 2.1 §17.5.3 and HTML §15.3.8: the cells of an HTML table are centered. Saka puts a baseline at the top.
    private func tableAlignment(_ cell: TableStructure.Cell, _ row: TableStructure.Row) -> CGFloat {
        switch tableVerticalAlign(cell, row) {
        case .baseline, .top: return 0
        case .middle: return 0.5
        case .bottom: return 1
        }
    }

    func tableVerticalAlign(_ cell: TableStructure.Cell, _ row: TableStructure.Row) -> TableStyle.VerticalAlign {
        let nodes: [NodeID] = [cell.nodes.count == 1 ? cell.nodes[0] : nil, row.node, row.group].compactMap({ $0 })
        let written: TableStyle.VerticalAlign? = nodes.lazy.compactMap({ inputs.style($0).layout.items.table.verticalAlign }).first
        let isHTML: Bool = cell.nodes.count == 1 && ["td", "th"].contains(inputs.tag(cell.nodes[0]) ?? "")
        return written ?? (isHTML ? .middle : .baseline)
    }

    // MARK: - Boxes

    func tableBoxes(_ id: LayoutID) -> [NodeID: LayoutID] {
        var boxes: [NodeID: LayoutID] = [:]
        var pending: [LayoutID] = [id]
        while let parent: LayoutID = pending.popLast() {
            for child: LayoutID in childrenIDs(of: parent) where isBlock(child) && isItem(child) {
                boxes[domID(of: child)] = child
                if isTableBox(child), tableRoot(of: child) == id { pending.append(child) }
            }
        }
        return boxes
    }
}
