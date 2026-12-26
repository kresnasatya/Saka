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
