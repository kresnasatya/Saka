// MARK: - GridColumns

struct GridColumns {
    let tracks: [TrackSize]
    let areas: [GridArea]

    // CSS Grid 1 §7.2.3.2: an empty column of "auto-fit" has no width, and the gaps beside it become one.
    func droppingEmpty(in range: Range<Int>) -> GridColumns {
        var isUsed: [Bool] = Array(repeating: false, count: tracks.count)
        for area: GridArea in areas {
            for column: Int in area.columns { isUsed[column] = true }
        }
        for column: Int in tracks.indices where !range.contains(column) { isUsed[column] = true }
        var positions: [Int] = []
        var count: Int = 0
        for used: Bool in isUsed {
            positions.append(count)
            if used { count += 1 }
        }
        positions.append(count)
        return GridColumns(
            tracks: zip(tracks, isUsed).filter({ $0.1 }).map({ $0.0 }),
            areas: areas.map({ (area: GridArea) -> GridArea in
                GridArea(columns: positions[area.columns.lowerBound]..<positions[area.columns.upperBound], rows: area.rows)
            })
        )
    }
}
