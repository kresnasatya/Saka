import Foundation

// MARK: - TableMeasurePass

extension LayoutTree {
    // MARK: - Which boxes

    func isTableBox(_ id: LayoutID) -> Bool {
        return isBlock(id) && !hasExtraNodes(id) && inputs.isTableBox(domID(of: id))
    }

    func isTableRoot(_ id: LayoutID) -> Bool {
        return isTableBox(id) && tableRoot(of: id) == id
    }

    // CSS 2.1 §17.2.1: a row belongs to a group or a table, and a group to a table.
    func tableRoot(of id: LayoutID) -> LayoutID {
        var top: LayoutID = id
        while let parent: LayoutID = parentID(of: top), isTableBox(parent), tableDisplay(top).fits(in: tableDisplay(parent)) { top = parent }
        return top
    }

    private func tableDisplay(_ id: LayoutID) -> LayoutStyle.Display {
        return hasExtraNodes(id) ? .inline : inputs.style(domID(of: id)).layout.display
    }

    // MARK: - Widths

    // CSS 2.1 §17.5.2: a table is as wide as its content, or as written, but never narrower than its columns.
    mutating func usedTableWidth(_ id: LayoutID, style: BlockStyle, zoom: CGFloat) -> CGFloat {
        let containing: CGFloat = width(blockAround(id)!)
        let space: SizeSpace = widthSpace(style, border: borderValues(id), containing: containing, zoom: zoom)
        let measure: TableMeasure = measureTable(id, zoom: zoom, available: containing)
        let limits: SizeLimits = style.box.size.widthLimits(in: space)
        if let written: CGFloat = style.box.size.content(style.box.size.width, in: space) {
            if hasFixedColumns(domID(of: id)) {
                return max(limits.clamp(written), tableColumnTracks(measure, of: domID(of: id), zoom: zoom, width: 0).extent)
            }
            return max(limits.clamp(written), measure.sizer.total.minContent)
        }
        let total: IntrinsicWidths = measure.sizer.total
        let available: CGFloat = max(0, containing - blockOutsideWidth(id, style: style, zoom: zoom))
        return max(limits.clamp(min(available, total.maxContent)), total.minContent)
    }

    @discardableResult
    mutating func measureTable(_ id: LayoutID, zoom: CGFloat, available: CGFloat) -> TableMeasure {
        profiler.count("layout.table.measured")
        let root: NodeID = domID(of: id)
        let structure: TableStructure = tableStructure(of: root)
        let old: TableLayout? = tableLayout(id)
        let boxes: [NodeID: LayoutID] = old == nil ? [:] : tableBoxes(id)
        var known: [NodeID: MeasuredWidths] = [:]
        let widths: [IntrinsicWidths] = tableContents(structure).map({ (nodes: [NodeID]) -> IntrinsicWidths in
            if let widths: MeasuredWidths = old?.measure.widths[nodes[0]], widths.zoom == zoom, widths.available == available,
                let box: LayoutID = boxes[nodes[0]], !blockLayoutNeeded(box), hasExtraNodes(box) ? self[block: box].content.extraNodes == nodes : nodes.count == 1
            {
                known[nodes[0]] = widths
                return widths.widths
            }
            let widths: IntrinsicWidths = tableContentWidths(nodes.map({ domView($0) }), zoom: zoom, available: available)
            known[nodes[0]] = MeasuredWidths(kind: .outer, zoom: zoom, available: available, widths: widths)
            return widths
        })
        let sizer: TableColumnSizer = tableSizer(structure, widths, of: root, zoom: zoom)
        let measure: TableMeasure = TableMeasure(structure: structure, sizer: sizer, widths: known, isFresh: true)
        var layout: TableLayout = old ?? TableLayout(measure: measure, columns: TableTracks(sizes: [], gaps: [0]), rows: nil, cells: [:])
        layout.measure = measure
        setTableLayout(layout, of: id)
        return measure
    }

    private func tableContentWidths(_ content: [LayoutDOMView], zoom: CGFloat, available: CGFloat) -> IntrinsicWidths {
        if let tree: LayoutTree = measuringContent { return tree.tableContentWidths(content.map({ tree.domView($0.id) }), zoom: zoom, available: available) }
        guard Self.isBox(content) else { return runWidths(content, zoom: zoom, available: available) }
        let ownZoom: CGFloat = zoom * (content[0].style.computed.box.zoom ?? 1)
        return limited(intrinsicWidths(of: content[0], zoom: ownZoom, available: available), of: content[0], zoom: ownZoom)
            .widened(by: outsideWidth(content[0], zoom: zoom))
    }

    func tableContents(_ structure: TableStructure) -> [[NodeID]] {
        return structure.cells.map({ $0.nodes }) + structure.captions.map({ [$0] })
    }

    func tableSizer(_ structure: TableStructure, _ widths: [IntrinsicWidths], of root: NodeID, zoom: CGFloat) -> TableColumnSizer {
        let cells: [TableColumnSizer.Cell] = zip(structure.cells, widths).map({ (cell: TableStructure.Cell, widths: IntrinsicWidths) -> TableColumnSizer.Cell in
            return TableColumnSizer.Cell(columns: cell.area.columns, widths: widths, written: writtenTableWidth(cell.nodes, zoom: zoom), isWide: cell.isWide)
        })
        let written: [TableColumnSizer.Written] = structure.columns.map({ writtenTableWidth([$0], zoom: zoom) })
        var sizer: TableColumnSizer = TableColumnSizer(cells: cells, written: written, gaps: tableColumnGaps(structure, of: root, zoom: zoom))
        for caption: IntrinsicWidths in widths.dropFirst(cells.count) { sizer.keep(caption.minContent) }
        return sizer
    }

    private func writtenTableWidth(_ nodes: [NodeID], zoom: CGFloat) -> TableColumnSizer.Written {
        if let tree: LayoutTree = measuringContent { return tree.writtenTableWidth(nodes, zoom: zoom) }
        let style: ComputedStyle = inputs.style(nodes[0])
        guard nodes.count == 1, case .tablePart = style.layout.display, let width: Length = style.box.size.width else { return .automatic }
        if width.percent > 0 { return .share(width.percent / 100) }
        guard width.px > 0 else { return .automatic }
        let ownZoom: CGFloat = zoom * (style.box.zoom ?? 1)
        let edges: CGFloat = inputs.contentEdges(nodes[0]).scaled(by: ownZoom).horizontal
        return .fixed(style.box.size.boxSizing.contentSize(specified: width.px * ownZoom, paddingAndBorder: edges) + edges)
    }

    // MARK: - Fixed layout

    // CSS 2.1 §17.5.2.1: the fixed layout needs a width.
    func hasFixedColumns(_ root: NodeID) -> Bool {
        let style: ComputedStyle = inputs.style(root)
        return style.layout.items.table.isFixed && style.box.size.width != nil
    }

    func tableColumnTracks(_ measure: TableMeasure, of root: NodeID, zoom: CGFloat, width: CGFloat) -> TableTracks {
        guard hasFixedColumns(root) else { return measure.sizer.tracks(in: width) }
        let count: Int = measure.structure.columnCount
        var written: [TableColumnSizer.Written] = Array(repeating: .automatic, count: count)
        for (index, node): (Int, NodeID) in measure.structure.columns.enumerated() { written[index] = writtenTableWidth([node], zoom: zoom) }
        for cell: TableStructure.Cell in measure.structure.cells where cell.area.rows.lowerBound == 0 {
            let open: [Int] = cell.area.columns.filter({ written[$0] == .automatic })
            for index: Int in open {
                switch writtenTableWidth(cell.nodes, zoom: zoom) {
                case .automatic: continue
                case .fixed(let width): written[index] = .fixed(width / CGFloat(open.count))
                case .share(let share): written[index] = .share(share / CGFloat(open.count))
                }
            }
        }
        return TableColumnSizer.fixedTracks(written, gaps: measure.sizer.gaps, in: width)
    }

    // MARK: - Gaps

    private func tableColumnGaps(_ structure: TableStructure, of root: NodeID, zoom: CGFloat) -> [CGFloat] {
        let count: Int = structure.columnCount
        let table: TableStyle = inputs.style(root).layout.items.table
        guard table.collapses else { return Array(repeating: table.spacing.across * zoom, count: count + 1) }
        let border: EdgeInsets = inputs.style(root).box.decoration.border.usedWidths.scaled(by: zoom)
        var lines: SharedLines = SharedLines(count: count, first: border.left, last: border.right)
        for cell: TableStructure.Cell in structure.cells {
            let own: EdgeInsets = tableCellBorder(cell, zoom: zoom)
            lines.add(cell.area.columns, start: own.left, end: own.right)
        }
        return lines.gaps
    }

    func tableRowGaps(_ structure: TableStructure, of root: NodeID, zoom: CGFloat) -> [CGFloat] {
        let count: Int = structure.rows.count
        let style: ComputedStyle = inputs.style(root)
        var gaps: [CGFloat] = Array(repeating: style.layout.items.table.spacing.down * zoom, count: count + 1)
        if style.layout.items.table.collapses {
            let border: EdgeInsets = style.box.decoration.border.usedWidths.scaled(by: zoom)
            var lines: SharedLines = SharedLines(count: count, first: border.top, last: border.bottom)
            for cell: TableStructure.Cell in structure.cells {
                let own: EdgeInsets = tableCellBorder(cell, zoom: zoom)
                let rows: Range<Int> = cell.area.rows
                let above: CGFloat = tableBorder(structure.rows[rows.lowerBound].node, zoom: zoom).top
                let below: CGFloat = tableBorder(structure.rows[rows.upperBound - 1].node, zoom: zoom).bottom
                lines.add(rows, start: above > 0 ? 0 : own.top, end: below > 0 ? 0 : own.bottom)
            }
            gaps = lines.gaps
        }
        for (index, row): (Int, TableStructure.Row) in structure.rows.enumerated() {
            guard let group: NodeID = row.group else { continue }
            let border: EdgeInsets = tableBorder(group, zoom: zoom)
            if index == 0 || structure.rows[index - 1].group != group { gaps[index] += border.top }
            if index == count - 1 || structure.rows[index + 1].group != group { gaps[index + 1] += border.bottom }
        }
        return gaps
    }

    func tableBorder(_ node: NodeID?, zoom: CGFloat) -> EdgeInsets {
        return node.map({ inputs.style($0).box.decoration.border.usedWidths.scaled(by: zoom) }) ?? .zero
    }

    private func tableCellBorder(_ cell: TableStructure.Cell, zoom: CGFloat) -> EdgeInsets {
        guard cell.nodes.count == 1, inputs.style(cell.nodes[0]).layout.display.isBlockLevel else { return .zero }
        return tableBorder(cell.nodes[0], zoom: zoom)
    }
}

// MARK: - SharedLines

// CSS 2.1 §17.6.2: borders that meet are one line. Saka lays the narrower one over the other.
private struct SharedLines {
    private var starts: [CGFloat]
    private var ends: [CGFloat]

    init(count: Int, first: CGFloat, last: CGFloat) {
        self.starts = Array(repeating: .infinity, count: count + 1)
        self.ends = Array(repeating: .infinity, count: count + 1)
        self.ends[0] = first
        self.starts[count] = last
    }

    mutating func add(_ range: Range<Int>, start: CGFloat, end: CGFloat) {
        starts[range.lowerBound] = min(starts[range.lowerBound], start)
        ends[range.upperBound] = min(ends[range.upperBound], end)
    }

    var gaps: [CGFloat] {
        return zip(starts, ends).map({ (start: CGFloat, end: CGFloat) -> CGFloat in
            let shared: CGFloat = min(start, end)
            return shared.isFinite && start.isFinite && end.isFinite ? -shared : 0
        })
    }
}

// MARK: - Nesting

private extension LayoutStyle.Display {
    func fits(in parent: LayoutStyle.Display) -> Bool {
        guard case .tablePart(let part) = self else { return false }
        if part.isGroup { return parent.inner == .table }
        guard part == .row else { return false }
        if case .tablePart(let outer) = parent { return outer.isGroup }
        return parent.inner == .table
    }
}
