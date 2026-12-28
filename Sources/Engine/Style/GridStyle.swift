import Foundation

// MARK: - GridStyle

struct GridStyle: Hashable {
    var columns: TrackList
    var place: Place

    static let initial: GridStyle = GridStyle(
        columns: .none,
        place: Place(columns: .automatic, rows: .automatic)
    )

    // CSS Grid 1 §5.4: a grid may be limited as long as it has the lines -10000 to 10000.
    static let trackLimit: Int = 10_000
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
        case .gridColumnStart: return place.columns.start == other.place.columns.start
        case .gridColumnEnd: return place.columns.end == other.place.columns.end
        case .gridRowStart: return place.rows.start == other.place.rows.start
        case .gridRowEnd: return place.rows.end == other.place.rows.end
        default: return true
        }
    }
}
