// MARK: - GridPlacement

struct GridPlacement: Equatable {
    let areas: [GridArea]
    let leadingColumns: Int
    let columnCount: Int
    let rowCount: Int

    init(_ places: [GridStyle.Place], explicitColumns: Int) {
        var placer: GridPlacer = GridPlacer(places, explicitColumns: explicitColumns)
        placer.placeRowLocked()
        placer.findColumns(explicit: explicitColumns)
        placer.placeRemaining()
        let areas: [GridArea] = placer.areas
        let columns: Range<Int> = placer.columns
        let firstRow: Int = min(0, areas.map({ $0.rows.lowerBound }).min() ?? 0)
        let lastRow: Int = max(0, areas.map({ $0.rows.upperBound }).max() ?? 0)
        self.areas = areas.map({ (area: GridArea) -> GridArea in
            GridArea(columns: area.columns.moved(by: -columns.lowerBound), rows: area.rows.moved(by: -firstRow))
        })
        self.leadingColumns = -columns.lowerBound
        self.columnCount = columns.count
        self.rowCount = lastRow - firstRow
    }
}

// MARK: - GridPlacer

// CSS Grid 1 §8.5: sparse packing, row by row. Lines count from 0 at the start of the explicit grid.
private struct GridPlacer {
    private let slots: [(columns: Slot, rows: Slot)]
    private var placed: [GridArea?]
    private var occupied: [GridArea] = []
    private(set) var columns: Range<Int>

    private enum Slot {
        case fixed(Range<Int>)
        case automatic(span: Int)
    }

    init(_ places: [GridStyle.Place], explicitColumns: Int) {
        self.slots = places.map({ (Self.slot($0.columns, explicit: explicitColumns), Self.slot($0.rows, explicit: 0)) })
        self.placed = Array(repeating: nil, count: places.count)
        self.columns = 0..<explicitColumns
        for index: Int in slots.indices {
            guard case .fixed(let columns) = slots[index].columns, case .fixed(let rows) = slots[index].rows else { continue }
            place(index, GridArea(columns: columns, rows: rows))
        }
    }

    var areas: [GridArea] {
        return placed.compactMap({ $0 })
    }

    // MARK: - Lines

    // CSS Grid 1 §8.3.1: lines in the wrong order are swapped, a second equal line and a second
    // span are left out.
    private static func slot(_ lines: GridStyle.Lines, explicit count: Int) -> Slot {
        func index(_ number: Int) -> Int {
            return number > 0 ? number - 1 : count + 1 + number
        }
        switch (lines.start, lines.end) {
        case (.number(let start), .number(let end)):
            let first: Int = min(index(start), index(end))
            let last: Int = max(index(start), index(end))
            return .fixed(limited(first..<max(last, first + 1)))
        case (.number(let start), .span(let span)): return .fixed(limited(index(start)..<(index(start) + span)))
        case (.number(let start), .auto): return .fixed(limited(index(start)..<(index(start) + 1)))
        case (.span(let span), .number(let end)): return .fixed(limited((index(end) - span)..<index(end)))
        case (.auto, .number(let end)): return .fixed(limited((index(end) - 1)..<index(end)))
        case (.span(let span), .auto), (.span(let span), .span), (.auto, .span(let span)): return .automatic(span: span)
        case (.auto, .auto): return .automatic(span: 1)
        }
    }

    // CSS Grid 1 §5.4: an area outside the limited grid moves into its last track on that side.
    private static func limited(_ range: Range<Int>) -> Range<Int> {
        let limit: Int = GridStyle.trackLimit
        let start: Int = max(-limit, min(range.lowerBound, limit - 1))
        return start..<max(start + 1, min(range.upperBound, limit))
    }

    // MARK: - Steps

    mutating func placeRowLocked() {
        var nextColumn: [Int: Int] = [:]
        for index: Int in slots.indices {
            guard case .automatic(let span) = slots[index].columns, case .fixed(let rows) = slots[index].rows else { continue }
            var area: GridArea = GridArea(columns: 0..<span, rows: rows).atColumn(nextColumn[rows.lowerBound] ?? 0)
            while let next: Int = blockers(of: area).map({ $0.columns.upperBound }).max() {
                area = area.atColumn(next)
            }
            nextColumn[rows.lowerBound] = area.columns.upperBound
            area.columns = Self.limited(area.columns)
            place(index, area)
        }
    }

    mutating func findColumns(explicit count: Int) {
        var first: Int = 0
        var last: Int = count
        var widest: Int = 0
        for index: Int in slots.indices {
            switch slots[index].columns {
            case .fixed(let range):
                first = min(first, range.lowerBound)
                last = max(last, range.upperBound)
            case .automatic(let span):
                guard let area: GridArea = placed[index] else {
                    widest = max(widest, span)
                    continue
                }
                last = max(last, area.columns.upperBound)
            }
        }
        columns = first..<max(last, first + widest)
    }

    mutating func placeRemaining() {
        var row: Int = min(0, occupied.map({ $0.rows.lowerBound }).min() ?? 0)
        var column: Int = columns.lowerBound
        for index: Int in slots.indices where placed[index] == nil {
            guard case .automatic(let height) = slots[index].rows else { continue }
            var area: GridArea
            switch slots[index].columns {
            case .fixed(let range):
                if range.lowerBound < column { row += 1 }
                area = GridArea(columns: range, rows: row..<(row + height))
                while let next: Int = blockers(of: area).map({ $0.rows.upperBound }).max() {
                    area.rows = next..<(next + height)
                }
            case .automatic(let span):
                area = GridArea(columns: column..<(column + span), rows: row..<(row + height))
                while true {
                    if area.columns.upperBound > columns.upperBound {
                        let next: Int = area.rows.lowerBound + 1
                        area = GridArea(columns: columns.lowerBound..<(columns.lowerBound + span), rows: next..<(next + height))
                        forgetRows(before: next)
                    }
                    guard let next: Int = blockers(of: area).map({ $0.columns.upperBound }).max() else { break }
                    area = area.atColumn(next)
                }
            }
            placed[index] = area
            row = area.rows.lowerBound
            column = area.columns.upperBound
            forgetRows(before: row)
            if height > 1 { occupied.append(area) }
        }
    }

    // MARK: - Helpers

    private mutating func place(_ index: Int, _ area: GridArea) {
        placed[index] = area
        occupied.append(area)
    }

    private func blockers(of area: GridArea) -> [GridArea] {
        return occupied.filter({ $0.overlaps(area) })
    }

    private mutating func forgetRows(before row: Int) {
        occupied.removeAll(where: { $0.rows.upperBound <= row })
    }
}

// MARK: - Moving

private extension GridArea {
    func atColumn(_ column: Int) -> GridArea {
        return GridArea(columns: column..<(column + columns.count), rows: rows)
    }
}

private extension Range where Bound == Int {
    func moved(by distance: Int) -> Range<Int> {
        return (lowerBound + distance)..<(upperBound + distance)
    }
}
