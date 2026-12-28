import Foundation

// MARK: - GridTemplate

struct GridTemplate {
    let columns: [TrackSize]
    let gap: CGFloat
    let space: GridSpace
    private let droppable: Range<Int>

    // CSS Grid 1 §7.2.1: a percentage of a size that depends on the columns is "auto".
    init(_ style: ItemsStyle, space: GridSpace, zoom: CGFloat) {
        let gap: CGFloat = max(0, style.gap.column?.resolved(available: space.length ?? 0, zoom: zoom) ?? 0)
        var columns: [TrackSize] = style.grid.columns.tracks.map({ $0.resolved(in: space, zoom: zoom) })
        var droppable: Range<Int> = 0..<0
        if let repetition: TrackList.Repetition = style.grid.columns.repetition {
            let tracks: [TrackSize] = repetition.tracks.map({ $0.resolved(in: space, zoom: zoom) })
            let count: Int = Self.repetitions(of: tracks, beside: columns, width: space.length, gap: gap)
            let repeated: [TrackSize] = Array(repeatElement(tracks, count: count).joined())
            columns.insert(contentsOf: repeated, at: repetition.index)
            if repetition.dropsEmpty { droppable = repetition.index..<(repetition.index + repeated.count) }
        }
        self.columns = columns
        self.gap = gap
        self.space = space
        self.droppable = droppable
    }

    // CSS Grid 1 §7.2.3.2: as many as fit, but at least one. A track counts with 1px or more.
    private static func repetitions(of tracks: [TrackSize], beside others: [TrackSize], width: CGFloat?, gap: CGFloat) -> Int {
        guard let width: CGFloat else { return 1 }
        let taken: CGFloat = others.reduce(0, { $0 + $1.repeatedWidth + gap })
        let each: CGFloat = tracks.reduce(0, { $0 + max(1, $1.repeatedWidth) + gap })
        let rounding: CGFloat = 0.001
        let fitting: CGFloat = ((width + gap - taken + rounding) / each).rounded(.down)
        let limit: Int = max(1, (GridStyle.trackLimit - others.count) / tracks.count)
        return Int(max(1, min(fitting, CGFloat(limit))))
    }

    // CSS Grid 1 §7.5: a column that is used but not named is "auto".
    func columns(for placement: GridPlacement) -> GridColumns {
        let trailing: Int = placement.columnCount - placement.leadingColumns - columns.count
        let tracks: [TrackSize] = Array(repeating: .auto, count: placement.leadingColumns) + columns + Array(repeating: .auto, count: trailing)
        let all: GridColumns = GridColumns(tracks: tracks, areas: placement.areas)
        guard !droppable.isEmpty else { return all }
        return all.droppingEmpty(in: (droppable.lowerBound + placement.leadingColumns)..<(droppable.upperBound + placement.leadingColumns))
    }
}

// MARK: - Resolving

private extension TrackSize {
    func resolved(in space: GridSpace, zoom: CGFloat) -> TrackSize {
        return TrackSize(minimum: minimum.resolved(in: space, zoom: zoom), maximum: maximum.resolved(in: space, zoom: zoom))
    }

    var repeatedWidth: CGFloat {
        return max(minimum.width, maximum.width)
    }
}

private extension TrackSize.Breadth {
    func resolved(in space: GridSpace, zoom: CGFloat) -> TrackSize.Breadth {
        guard case .length(let length) = self else { return self }
        guard space.length != nil || length.percent == 0 else { return .auto }
        return .length(.px(max(0, length.resolved(available: space.length ?? 0, zoom: zoom))))
    }

    var width: CGFloat {
        guard case .length(let length) = self else { return 0 }
        return length.px
    }
}
