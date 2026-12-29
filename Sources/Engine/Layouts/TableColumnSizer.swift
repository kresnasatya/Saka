import Foundation

// MARK: - TableColumnSizer

// CSS 2.1 §17.5.2 and CSS Tables 3 §3.9 and §3.10
struct TableColumnSizer {
    struct Cell {
        let columns: Range<Int>
        let widths: IntrinsicWidths
        let written: Written
        var isWide: Bool = false
    }

    enum Written: Equatable {
        case automatic
        case fixed(CGFloat)
        case share(CGFloat)
    }

    let gaps: [CGFloat]
    private var columns: Columns
    private var floor: CGFloat = 0

    private struct Columns {
        var minimum: [CGFloat]
        var maximum: [CGFloat]
        var share: [CGFloat]
        var isFixed: [Bool]
    }

    init(cells: [Cell], written: [Written], gaps: [CGFloat]) {
        let count: Int = gaps.count - 1
        self.gaps = gaps
        self.columns = Columns(
            minimum: Array(repeating: 0, count: count),
            maximum: Array(repeating: 0, count: count),
            share: Array(repeating: 0, count: count),
            isFixed: Array(repeating: false, count: count)
        )
        for (index, width): (Int, Written) in written.enumerated() { add(IntrinsicWidths.zero, width, to: index) }
        for cell: Cell in cells where cell.columns.count == 1 && !cell.isWide { add(cell.widths, cell.written, to: cell.columns.lowerBound) }
        for cell: Cell in cells.filter({ $0.isWide || $0.columns.count > 1 }).sorted(by: { $0.columns.count < $1.columns.count }) { spread(cell) }
        limitShares()
    }

    // The table is never narrower than this, such as the longest word of its caption.
    mutating func keep(_ width: CGFloat) {
        floor = max(floor, width)
    }

    // MARK: - Measures

    private mutating func add(_ widths: IntrinsicWidths, _ written: Written, to column: Int) {
        columns.minimum[column] = max(columns.minimum[column], widths.minContent)
        columns.maximum[column] = max(columns.maximum[column], widths.maxContent, columns.minimum[column])
        switch written {
        case .automatic: return
        case .share(let share): columns.share[column] = max(columns.share[column], share)
        case .fixed(let width):
            columns.maximum[column] = columns.isFixed[column] ? max(columns.maximum[column], width) : max(columns.minimum[column], width)
            columns.isFixed[column] = true
        }
    }

    // CSS Tables 3 §3.8.3: a cell across columns gives them what it needs more than they have.
    private mutating func spread(_ cell: Cell) {
        let range: Range<Int> = cell.columns
        let between: CGFloat = gaps[(range.lowerBound + 1)..<range.upperBound].reduce(0, +)
        let open: [Int] = range.filter({ columns.share[$0] == 0 && !columns.isFixed[$0] })
        if case .share(let share) = cell.written {
            columns.share.share(share - columns.share[range].reduce(0, +), over: range.filter({ columns.share[$0] == 0 }), by: columns.maximum)
        }
        var largest: CGFloat = cell.widths.maxContent
        if case .fixed(let width) = cell.written { largest = max(cell.widths.minContent, width) }
        let targets: [Int] = open.isEmpty ? Array(range) : open
        let weights: [CGFloat] = range.allSatisfy({ columns.share[$0] > 0 }) ? columns.share : columns.maximum
        columns.maximum.share(largest - between - columns.maximum[range].reduce(0, +), over: targets, by: weights)
        var needed: CGFloat = cell.widths.minContent - between - columns.minimum[range].reduce(0, +)
        for index: Int in range where columns.isFixed[index] && needed > 0 {
            let taken: CGFloat = min(needed, columns.maximum[index] - columns.minimum[index])
            columns.minimum[index] += taken
            needed -= taken
        }
        columns.minimum.share(needed, over: targets, by: weights)
        for index: Int in range { columns.maximum[index] = max(columns.maximum[index], columns.minimum[index]) }
    }

    private mutating func limitShares() {
        var left: CGFloat = 1
        for index: Int in columns.share.indices {
            columns.share[index] = min(columns.share[index], left)
            left -= columns.share[index]
        }
    }

    // MARK: - The whole table

    private var gapTotal: CGFloat {
        return columns.minimum.isEmpty ? 0 : gaps.reduce(0, +)
    }

    var total: IntrinsicWidths {
        let minimum: CGFloat = max(floor, columns.minimum.reduce(0, +) + gapTotal)
        var largest: CGFloat = columns.maximum.reduce(0, +)
        let shares: CGFloat = columns.share.reduce(0, +)
        if shares > 0 {
            let rest: CGFloat = columns.maximum.indices.reduce(0, { $0 + (columns.share[$1] == 0 ? columns.maximum[$1] : 0) })
            for index: Int in columns.share.indices where columns.share[index] > 0 {
                largest = max(largest, columns.maximum[index] / columns.share[index])
            }
            if rest > 0 { largest = max(largest, shares < 1 ? rest / (1 - shares) : Self.widest) }
        }
        return IntrinsicWidths(minContent: minimum, maxContent: max(minimum, largest + gapTotal))
    }

    private static let widest: CGFloat = 1_000_000

    // CSS Tables 3 §3.9.3: between two guesses every column takes the same part of the way.
    func tracks(in width: CGFloat) -> TableTracks {
        let available: CGFloat = max(0, width - gapTotal)
        let indices: Range<Int> = columns.minimum.indices
        let shared: [CGFloat] = indices.map({ columns.share[$0] > 0 ? max(columns.minimum[$0], columns.share[$0] * available) : columns.minimum[$0] })
        let fixed: [CGFloat] = indices.map({ columns.share[$0] == 0 && columns.isFixed[$0] ? columns.maximum[$0] : shared[$0] })
        let largest: [CGFloat] = indices.map({ columns.share[$0] == 0 ? columns.maximum[$0] : shared[$0] })
        var lower: [CGFloat] = columns.minimum
        for upper: [CGFloat] in [shared, fixed, largest] {
            let start: CGFloat = lower.reduce(0, +)
            let end: CGFloat = upper.reduce(0, +)
            if available <= start { break }
            if available < end {
                let part: CGFloat = (available - start) / (end - start)
                lower = indices.map({ lower[$0] + (upper[$0] - lower[$0]) * part })
                return TableTracks(sizes: lower, gaps: gaps)
            }
            lower = upper
        }
        lower.share(available - lower.reduce(0, +), over: growing, by: growing.contains(where: { columns.share[$0] == 0 }) ? columns.maximum : columns.share)
        return TableTracks(sizes: lower, gaps: gaps)
    }

    // CSS Tables 3 §3.10: what is left goes to the columns without a width, then to those with one, then to the shares, and at last to empty columns.
    private var growing: [Int] {
        let indices: Range<Int> = columns.minimum.indices
        let open: [Int] = indices.filter({ columns.share[$0] == 0 && !columns.isFixed[$0] })
        let filled: [Int] = open.filter({ columns.maximum[$0] > 0 })
        if !filled.isEmpty { return filled }
        let fixed: [Int] = indices.filter({ columns.share[$0] == 0 && columns.isFixed[$0] })
        if !fixed.isEmpty { return fixed }
        let shares: [Int] = indices.filter({ columns.share[$0] > 0 })
        return shares.isEmpty ? open : shares
    }

    // MARK: - Fixed layout

    // CSS 2.1 §17.5.2.1: columns without a width share what is left.
    static func fixedTracks(_ written: [Written], gaps: [CGFloat], in width: CGFloat) -> TableTracks {
        let available: CGFloat = max(0, width - (written.isEmpty ? 0 : gaps.reduce(0, +)))
        var sizes: [CGFloat] = written.map({ (column: Written) -> CGFloat in
            switch column {
            case .automatic: return 0
            case .fixed(let width): return width
            case .share(let share): return share * available
            }
        })
        let open: [Int] = written.indices.filter({ written[$0] == .automatic })
        let left: CGFloat = available - sizes.reduce(0, +)
        sizes.share(left, over: open.isEmpty ? Array(written.indices) : open, by: open.isEmpty ? sizes : Array(repeating: 0, count: sizes.count))
        return TableTracks(sizes: sizes, gaps: gaps)
    }
}
