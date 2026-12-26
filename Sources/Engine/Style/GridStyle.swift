import Foundation

// MARK: - GridStyle

struct GridStyle: Hashable {
    var columns: TrackList
    var gap: Gap
    var place: Place
    var alignment: Alignment

    static let initial: GridStyle = GridStyle(
        columns: .none,
        gap: Gap(row: nil, column: nil),
        place: Place(columns: .automatic, rows: .automatic),
        alignment: Alignment(alignItems: .normal, justifyItems: .normal, alignSelf: nil, justifySelf: nil)
    )

    // CSS Grid 1 §5.4: a grid may be limited as long as it has the lines -10000 to 10000.
    static let trackLimit: Int = 10_000
}

// MARK: - Gap

extension GridStyle {
    struct Gap: Hashable {
        var row: Length?
        var column: Length?
    }
}

// MARK: - Alignment

extension GridStyle {
    // CSS Grid 1 §10.3 and §10.4: an item without its own alignment takes the one of its grid.
    struct Alignment: Hashable {
        var alignItems: ItemAlignment
        var justifyItems: ItemAlignment
        var alignSelf: ItemAlignment?
        var justifySelf: ItemAlignment?
    }
}

// MARK: - Place

extension GridStyle {
    struct Place: Hashable {
        var columns: Lines
        var rows: Lines
    }

    struct Lines: Hashable {
        var start: Line
        var end: Line

        static let automatic: Lines = Lines(start: .auto, end: .auto)
    }

    // CSS Grid 1 §8.3
    enum Line: Hashable {
        case auto
        case number(Int)
        case span(Int)
    }
}

// MARK: - Diff

extension GridStyle {
    func matches(_ other: GridStyle, for property: StyleProperty) -> Bool {
        switch property {
        case .gridTemplateColumns: return columns == other.columns
        case .rowGap: return gap.row == other.gap.row
        case .columnGap: return gap.column == other.gap.column
        case .gridColumnStart: return place.columns.start == other.place.columns.start
        case .gridColumnEnd: return place.columns.end == other.place.columns.end
        case .gridRowStart: return place.rows.start == other.place.rows.start
        case .gridRowEnd: return place.rows.end == other.place.rows.end
        case .alignItems: return alignment.alignItems == other.alignment.alignItems
        case .justifyItems: return alignment.justifyItems == other.alignment.justifyItems
        case .alignSelf: return alignment.alignSelf == other.alignment.alignSelf
        case .justifySelf: return alignment.justifySelf == other.alignment.justifySelf
        default: return true
        }
    }
}
