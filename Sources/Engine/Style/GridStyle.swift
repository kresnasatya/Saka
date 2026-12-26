import Foundation

// MARK: - GridStyle

struct GridStyle: Hashable {
    var columns: [TrackSize]
    var gap: Gap
    var place: Place

    static let initial: GridStyle = GridStyle(
        columns: [],
        gap: Gap(row: nil, column: nil),
        place: Place(columns: .automatic, rows: .automatic)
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
