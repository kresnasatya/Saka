import Foundation

// MARK: - GridTemplate

struct GridTemplate {
    let columns: [TrackSize]
    let gap: CGFloat
    let space: GridSpace

    // CSS Grid 1 §7.2.1: a percentage of a size that depends on the columns is "auto".
    init(_ style: GridStyle, space: GridSpace, zoom: CGFloat) {
        self.columns = style.columns.map({ $0.resolved(in: space, zoom: zoom) })
        self.gap = max(0, style.gap.column?.resolved(available: space.length ?? 0, zoom: zoom) ?? 0)
        self.space = space
    }

    // CSS Grid 1 §7.5: a column that is used but not named is "auto".
    func tracks(for placement: GridPlacement) -> [TrackSize] {
        let trailing: Int = placement.columnCount - placement.leadingColumns - columns.count
        return Array(repeating: .auto, count: placement.leadingColumns) + columns + Array(repeating: .auto, count: trailing)
    }
}

// MARK: - Resolving

private extension TrackSize {
    func resolved(in space: GridSpace, zoom: CGFloat) -> TrackSize {
        return TrackSize(minimum: minimum.resolved(in: space, zoom: zoom), maximum: maximum.resolved(in: space, zoom: zoom))
    }
}

private extension TrackSize.Breadth {
    func resolved(in space: GridSpace, zoom: CGFloat) -> TrackSize.Breadth {
        guard case .length(let length) = self else { return self }
        guard space.length != nil || length.percent == 0 else { return .auto }
        return .length(.px(max(0, length.resolved(available: space.length ?? 0, zoom: zoom))))
    }
}
