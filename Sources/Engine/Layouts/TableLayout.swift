import Foundation

// MARK: - TableLayout

struct TableLayout {
    var measure: TableMeasure
    var columns: TableTracks
    var rows: TableTracks?
    var cells: [NodeID: ItemCell]
}

// MARK: - SharedTableLayout

// A block without a table pays for one pointer only.
final class SharedTableLayout {
    let value: TableLayout

    init(_ value: TableLayout) {
        self.value = value
    }
}
