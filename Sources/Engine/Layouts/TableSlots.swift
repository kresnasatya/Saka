// MARK: - TableSlots

// HTML §4.9.12 "algorithm for processing rows"
struct TableSlots {
    struct Span {
        let columns: Int
        let rows: Int
    }

    private var takenUntil: [Int] = []
    private var column: Int = 0

    mutating func startRow() {
        column = 0
    }

    // A span of 0 rows, and one that is too long, ends with the group.
    mutating func place(_ span: Span, row: Int, groupEnd: Int) -> GridArea {
        while column < takenUntil.count, takenUntil[column] > row { column += 1 }
        let end: Int = span.rows == 0 ? groupEnd : min(groupEnd, row + span.rows)
        let columns: Range<Int> = column..<(column + max(1, span.columns))
        while takenUntil.count < columns.upperBound { takenUntil.append(0) }
        for index: Int in columns { takenUntil[index] = max(takenUntil[index], end) }
        column = columns.upperBound
        return GridArea(columns: columns, rows: row..<end)
    }
}
