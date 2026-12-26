// MARK: - GridArea

struct GridArea: Equatable {
    var columns: Range<Int>
    var rows: Range<Int>

    func overlaps(_ other: GridArea) -> Bool {
        return columns.overlaps(other.columns) && rows.overlaps(other.rows)
    }
}
