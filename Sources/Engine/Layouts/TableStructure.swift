// MARK: - TableStructure

// HTML §4.9.12 and CSS 2.1 §17.5
struct TableStructure {
    let cells: [Cell]
    let rows: [Row]
    let captions: [NodeID]
    let columns: [NodeID]

    struct Cell {
        let nodes: [NodeID]
        let area: GridArea
        let isWide: Bool
    }

    // A row or a group that the page leaves out has no node.
    struct Row {
        let node: NodeID?
        let group: NodeID?
    }

    var columnCount: Int {
        return max(columns.count, cells.map({ $0.area.columns.upperBound }).max() ?? 0)
    }

    // CSS Tables 3 §3.5: a column in which no cell starts is one with the column before it.
    var withoutEmptyColumns: TableStructure {
        let starts: Set<Int> = Set(cells.map({ $0.area.columns.lowerBound }))
        guard starts.count < columnCount else { return self }
        var position: [Int] = [0]
        for index: Int in 0..<columnCount { position.append(position[index] + (starts.contains(index) ? 1 : 0)) }
        let cells: [Cell] = cells.map({ (cell: Cell) -> Cell in
            let area: GridArea = cell.area
            return Cell(nodes: cell.nodes, area: GridArea(columns: position[area.columns.lowerBound]..<position[area.columns.upperBound], rows: area.rows), isWide: cell.isWide)
        })
        return TableStructure(cells: cells, rows: rows, captions: captions, columns: columns.indices.filter({ starts.contains($0) }).map({ columns[$0] }))
    }
}
