import Foundation

// MARK: - ItemsStyle

struct ItemsStyle: Hashable {
    var gap: Gap
    var alignment: Alignment
    var grid: GridStyle
    var flex: FlexStyle
    var table: TableStyle

    static let initial: ItemsStyle = ItemsStyle(
        gap: Gap(row: nil, column: nil),
        alignment: Alignment(alignItems: .normal, justifyItems: .normal, alignSelf: nil, justifySelf: nil),
        grid: .initial,
        flex: .initial,
        table: .initial
    )
}

// MARK: - Gap

extension ItemsStyle {
    struct Gap: Hashable {
        var row: Length?
        var column: Length?
    }
}

// MARK: - Alignment

extension ItemsStyle {
    // CSS Grid 1 §10.3 and §10.4: an item without its own alignment takes the one of its container.
    struct Alignment: Hashable {
        var alignItems: ItemAlignment
        var justifyItems: ItemAlignment
        var alignSelf: ItemAlignment?
        var justifySelf: ItemAlignment?
    }
}

// MARK: - Diff

extension ItemsStyle {
    func matches(_ other: ItemsStyle, for property: StyleProperty) -> Bool {
        switch property {
        case .rowGap: return gap.row == other.gap.row
        case .columnGap: return gap.column == other.gap.column
        case .alignItems: return alignment.alignItems == other.alignment.alignItems
        case .justifyItems: return alignment.justifyItems == other.alignment.justifyItems
        case .alignSelf: return alignment.alignSelf == other.alignment.alignSelf
        case .justifySelf: return alignment.justifySelf == other.alignment.justifySelf
        case .flexDirection, .flexWrap, .justifyContent, .alignContent, .flexGrow, .flexShrink, .flexBasis, .order: return flex.matches(other.flex, for: property)
        case .borderSpacing, .borderCollapse, .tableLayout, .verticalAlign: return table.matches(other.table, for: property)
        default: return grid.matches(other.grid, for: property)
        }
    }
}
