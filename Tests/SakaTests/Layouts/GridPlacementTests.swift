import Testing

@testable import Engine

@Suite struct GridPlacementTests {
    private func place(_ css: String) -> GridStyle.Place {
        func lines(_ axis: String) -> GridStyle.Lines {
            let style: InlineStyle = InlineStyle(css)
            func line(_ side: String) -> GridStyle.Line { return GridDeclaration.line(style.value("grid-\(axis)-\(side)")) ?? .auto }
            return GridStyle.Lines(start: line("start"), end: line("end"))
        }
        return GridStyle.Place(columns: lines("column"), rows: lines("row"))
    }

    // One string for each item: "columns from-to, rows from-to", counted from 0.
    private func areas(_ items: [String], columns: Int) -> [String] {
        return GridPlacement(items.map(place), explicitColumns: columns).areas.map({ (area: GridArea) -> String in
            "\(area.columns.lowerBound)-\(area.columns.upperBound) \(area.rows.lowerBound)-\(area.rows.upperBound)"
        })
    }

    // CSS Grid 1 §8.5
    @Test func itemsFillTheRows() {
        #expect(areas(["", "", "", ""], columns: 3) == ["0-1 0-1", "1-2 0-1", "2-3 0-1", "0-1 1-2"])
        #expect(areas(["", ""], columns: 0) == ["0-1 0-1", "0-1 1-2"])
        #expect(areas([], columns: 2) == [])
    }

    @Test func aWideItemGoesToTheNextRowAndLeavesAHole() {
        #expect(areas(["", "", "grid-column: span 2", ""], columns: 3) == ["0-1 0-1", "1-2 0-1", "0-2 1-2", "2-3 1-2"])
        #expect(areas(["grid-column: span 5", ""], columns: 2) == ["0-5 0-1", "0-1 1-2"])
    }

    @Test func itemsFlowAroundChosenPlaces() {
        #expect(areas(["", "grid-area: 1 / 2", ""], columns: 2) == ["0-1 0-1", "1-2 0-1", "0-1 1-2"])
        #expect(areas(["grid-row: span 2", "", "", ""], columns: 2) == ["0-1 0-2", "1-2 0-1", "1-2 1-2", "0-1 2-3"])
        #expect(areas(["grid-area: 1 / 1 / span 2 / span 2", "", "", ""], columns: 3) == ["0-2 0-2", "2-3 0-1", "2-3 1-2", "0-1 2-3"])
    }

    @Test func aChosenColumnKeepsTheOrder() {
        #expect(areas(["grid-column: 2", "grid-column: 1", "grid-column: 1", ""], columns: 2) == ["1-2 0-1", "0-1 1-2", "0-1 2-3", "1-2 2-3"])
        #expect(areas(["grid-column: 2", "grid-column: 2"], columns: 2) == ["1-2 0-1", "1-2 1-2"])
    }

    @Test func aChosenRowComesFirst() {
        #expect(areas(["", "grid-row: 1", "grid-row: 1"], columns: 2) == ["0-1 1-2", "0-1 0-1", "1-2 0-1"])
        #expect(areas(["grid-area: 1 / 1", "grid-row: 1", "grid-row: 1"], columns: 2) == ["0-1 0-1", "1-2 0-1", "2-3 0-1"])
    }

    @Test func itemsMayShareACell() {
        #expect(areas(["grid-area: 1 / 1", "grid-area: 1 / 1", "grid-area: 1 / 2"], columns: 2) == ["0-1 0-1", "0-1 0-1", "1-2 0-1"])
    }

    // CSS Grid 1 §8.3 and §8.3.1
    @Test(arguments: [
        ("grid-column: 1 / 3", "0-2 0-1"), ("grid-column: 3 / 1", "0-2 0-1"), ("grid-column: 2 / 2", "1-2 0-1"), ("grid-column: 1 / -1", "0-3 0-1"), ("grid-column: -1", "3-4 0-1"), ("grid-column: -2", "2-3 0-1"),
        ("grid-column: span 2 / 4", "1-3 0-1"), ("grid-column: 2 / span 2", "1-3 0-1"), ("grid-column: auto / 3", "1-2 0-1"), ("grid-column: span 2 / span 3", "0-2 0-1"), ("grid-row: 1 / -1", "0-1 0-1"), ("grid-row: 3", "0-1 2-3"),
        ("grid-column: 6", "5-6 0-1"),
    ])
    func linesAndSpans(css: String, expected: String) {
        #expect(areas([css], columns: 3) == [expected])
    }

    // CSS Grid 1 §7.5
    @Test func linesBeforeTheFirstOneMakeColumnsAndRows() {
        let placement: GridPlacement = GridPlacement([place("grid-column: -5"), place("grid-row: -3"), place("")], explicitColumns: 2)
        #expect(placement.leadingColumns == 2)
        #expect(placement.columnCount == 4)
        #expect(placement.areas[0].columns == 0..<1)
        #expect(placement.areas[1] == GridArea(columns: 2..<3, rows: 0..<1))
        #expect(areas(["grid-column: span 3 / 2"], columns: 2) == ["0-3 0-1"])
    }

    // CSS Grid 1 §5.4
    @Test func hugeNumbersStopAtTheLimit() {
        let limit: Int = GridStyle.trackLimit
        let placement: GridPlacement = GridPlacement([place("grid-area: 99999999999 / 99999999999"), place("grid-area: 1 / 1 / span 99999999999 / span 99999999999")], explicitColumns: 1)
        #expect(placement.areas[0] == GridArea(columns: (limit - 1)..<limit, rows: (limit - 1)..<limit))
        #expect(placement.areas[1] == GridArea(columns: 0..<limit, rows: 0..<limit))
        #expect(placement.rowCount == limit)
    }

    @Test func manyItemsArePlacedQuickly() {
        let mixed: [GridStyle.Place] = (0..<20_000).map({ $0 % 10 == 0 ? place("grid-column: 2") : place($0 % 7 == 0 ? "grid-row: span 2" : "") })
        let start: ContinuousClock.Instant = .now
        let placement: GridPlacement = GridPlacement(mixed, explicitColumns: 4)
        #expect(placement.areas.count == 20_000)
        #expect(ContinuousClock.now - start < .seconds(2))
    }
}
