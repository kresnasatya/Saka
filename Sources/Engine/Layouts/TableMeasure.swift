// MARK: - TableMeasure

struct TableMeasure {
    let structure: TableStructure
    let sizer: TableColumnSizer
    let widths: [NodeID: MeasuredWidths]
    var isFresh: Bool
}
