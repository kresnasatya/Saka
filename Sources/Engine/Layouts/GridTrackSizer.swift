import Foundation

// MARK: - GridTrackSizer

// CSS Grid 1 §11.3: the track sizing algorithm. Percentages are lengths or "auto" before it starts.
struct GridTrackSizer {
    private let tracks: [TrackSize]
    private let space: GridSpace
    private let gap: CGFloat
    private var sizes: Sizes

    private struct Sizes {
        var base: [CGFloat]
        var limit: [CGFloat]
    }

    static func size(_ tracks: [TrackSize], items: [GridTrackItem], space: GridSpace, gap: CGFloat) -> GridTracks {
        var sizer: GridTrackSizer = GridTrackSizer(tracks, space: space, gap: gap)
        sizer.fitContent(items)
        sizer.maximize()
        sizer.expandFlexible(items)
        sizer.stretch()
        return GridTracks(sizes: sizer.sizes.base, gap: gap)
    }

    // CSS Grid 1 §11.4
    private init(_ tracks: [TrackSize], space: GridSpace, gap: CGFloat) {
        self.tracks = tracks
        self.space = space
        self.gap = gap
        let base: [CGFloat] = tracks.map({ $0.minimum.pixels ?? 0 })
        self.sizes = Sizes(base: base, limit: zip(tracks, base).map({ max($0.maximum.pixels ?? .infinity, $1) }))
    }

    // MARK: - Content

    private enum Step: CaseIterable {
        case intrinsicMinimum
        case contentMinimum
        case limitedMaxContentMinimum
        case maxContentMinimum
        case intrinsicMaximum
        case maxContentMaximum

        var changesLimit: Bool {
            return self == .intrinsicMaximum || self == .maxContentMaximum
        }
    }

    // CSS Grid 1 §11.5: items over fewer tracks come first, and items over flexible tracks last.
    private mutating func fitContent(_ items: [GridTrackItem]) {
        guard tracks.contains(where: { $0.minimum.isIntrinsic || $0.maximum.isIntrinsic }) else { return }
        var bySpan: [Int: [GridTrackItem]] = [:]
        var flexible: [GridTrackItem] = []
        for item: GridTrackItem in items {
            if crossesFlexible(item) {
                flexible.append(item)
            } else {
                bySpan[item.tracks.count, default: []].append(item)
            }
        }
        fitSingle(bySpan.removeValue(forKey: 1) ?? [])
        for span: Int in bySpan.keys.sorted() {
            fit(bySpan[span] ?? [], onlyFlexible: false)
        }
        if flexible.allSatisfy({ $0.tracks.count == 1 }) {
            fitSingle(flexible)
        } else {
            fit(flexible, onlyFlexible: true)
        }
        for index: Int in tracks.indices where sizes.limit[index].isInfinite {
            sizes.limit[index] = sizes.base[index]
        }
    }

    private mutating func fitSingle(_ items: [GridTrackItem]) {
        for item: GridTrackItem in items {
            let index: Int = item.tracks.lowerBound
            let track: TrackSize = tracks[index]
            for step: Step in Step.allCases where Self.affects(track, step, space) {
                let size: CGFloat = contribution(of: item, step)
                if !step.changesLimit {
                    sizes.base[index] = max(sizes.base[index], size)
                } else if sizes.limit[index].isInfinite {
                    sizes.limit[index] = size
                } else {
                    sizes.limit[index] = max(sizes.limit[index], size)
                }
            }
            sizes.limit[index] = max(sizes.limit[index], sizes.base[index])
        }
    }

    private mutating func fit(_ items: [GridTrackItem], onlyFlexible: Bool) {
        guard !items.isEmpty else { return }
        var growable: Set<Int> = []
        for step: Step in Step.allCases {
            let isAffected: (Int) -> Bool = { [tracks, space] (index: Int) -> Bool in
                (!onlyFlexible || tracks[index].maximum.factor != nil) && Self.affects(tracks[index], step, space)
            }
            var planned: [Int: CGFloat] = [:]
            for item: GridTrackItem in items {
                let affected: [Int] = item.tracks.filter(isAffected)
                guard !affected.isEmpty else { continue }
                for (index, increase): (Int, CGFloat) in increases(for: item, affected, step, growable) {
                    planned[index] = max(planned[index] ?? 0, increase)
                }
            }
            grow(by: planned, step, &growable)
        }
    }

    private static func affects(_ track: TrackSize, _ step: Step, _ space: GridSpace) -> Bool {
        switch step {
        case .intrinsicMinimum: return track.minimum.isIntrinsic
        case .contentMinimum: return track.minimum == .minContent || track.minimum == .maxContent
        case .limitedMaxContentMinimum: return space == .maxContent && (track.minimum == .auto || track.minimum == .maxContent)
        case .maxContentMinimum: return track.minimum == .maxContent
        case .intrinsicMaximum: return track.maximum.isIntrinsic
        case .maxContentMaximum: return track.maximum == .auto || track.maximum == .maxContent
        }
    }

    private mutating func grow(by planned: [Int: CGFloat], _ step: Step, _ growable: inout Set<Int>) {
        for (index, increase): (Int, CGFloat) in planned {
            if !step.changesLimit {
                sizes.base[index] += increase
                sizes.limit[index] = max(sizes.limit[index], sizes.base[index])
            } else if sizes.limit[index].isInfinite {
                sizes.limit[index] = sizes.base[index] + increase
                if step == .intrinsicMaximum { growable.insert(index) }
            } else {
                sizes.limit[index] += increase
            }
        }
    }

    // MARK: - Contributions

    // CSS Grid 1 §11.5: the limited contributions stay within the fixed sizes an item covers.
    private func contribution(of item: GridTrackItem, _ step: Step) -> CGFloat {
        let smallest: CGFloat = smallestContribution(of: item)
        switch step {
        case .intrinsicMinimum:
            guard space.length == nil else { return smallest }
            return max(smallest, min(item.widths.minContent, fixedMaximum(over: item.tracks)))
        case .limitedMaxContentMinimum: return max(smallest, min(item.widths.maxContent, fixedMaximum(over: item.tracks)))
        case .contentMinimum, .intrinsicMaximum: return item.widths.minContent
        case .maxContentMinimum, .maxContentMaximum: return item.widths.maxContent
        }
    }

    // CSS Grid 1 §6.6
    private func smallestContribution(of item: GridTrackItem) -> CGFloat {
        switch item.minimum {
        case .size: return item.widths.minContent
        case .none: return item.edges
        case .written(let size): return item.edges + size
        case .content:
            guard item.tracks.contains(where: { tracks[$0].minimum == .auto }), item.tracks.count == 1 || !crossesFlexible(item) else { return item.edges }
            return max(item.edges, min(item.widths.minContent, fixedMaximum(over: item.tracks)))
        }
    }

    private func fixedMaximum(over range: Range<Int>) -> CGFloat {
        var total: CGFloat = gaps(in: range)
        for index: Int in range {
            guard let size: CGFloat = tracks[index].maximum.pixels else { return .infinity }
            total += size
        }
        return total
    }

    private func gaps(in range: Range<Int>) -> CGFloat {
        return gap * CGFloat(max(0, range.count - 1))
    }

    private func crossesFlexible(_ item: GridTrackItem) -> Bool {
        return item.tracks.contains(where: { tracks[$0].maximum.factor != nil })
    }

    // MARK: - Extra space

    // CSS Grid 1 §11.5.1
    private func increases(for item: GridTrackItem, _ affected: [Int], _ step: Step, _ growable: Set<Int>) -> [Int: CGFloat] {
        var used: CGFloat = gaps(in: item.tracks)
        for index: Int in item.tracks {
            used += step.changesLimit && sizes.limit[index].isFinite ? sizes.limit[index] : sizes.base[index]
        }
        var remaining: CGFloat = max(0, contribution(of: item, step) - used)
        var result: [Int: CGFloat] = [:]
        for index: Int in affected { result[index] = 0 }
        guard remaining > 0 else { return result }
        if tracks[affected[0]].maximum.factor != nil {
            shareByFactor(remaining, affected, &result)
            return result
        }
        let room: (Int) -> CGFloat = { (index: Int) -> CGFloat in
            guard step.changesLimit else { return sizes.limit[index] - sizes.base[index] }
            return sizes.limit[index].isInfinite || growable.contains(index) ? .infinity : 0
        }
        remaining = Self.share(remaining, affected, room: room, &result)
        if !step.changesLimit, affected.count < item.tracks.count {
            remaining = Self.share(remaining, item.tracks.filter({ result[$0] == nil }), room: room, &result)
        }
        guard remaining > 0 else { return result }
        let needsMaxContent: Bool = step == .maxContentMinimum || step == .limitedMaxContentMinimum
        let preferred: [Int] = affected.filter({ (index: Int) -> Bool in
            let maximum: TrackSize.Breadth = tracks[index].maximum
            return needsMaxContent ? maximum == .auto || maximum == .maxContent : maximum.isIntrinsic
        })
        _ = Self.share(remaining, preferred.isEmpty ? affected : preferred, room: { (_: Int) -> CGFloat in .infinity }, &result)
        return result
    }

    private func shareByFactor(_ space: CGFloat, _ affected: [Int], _ result: inout [Int: CGFloat]) {
        let factors: [CGFloat] = affected.map({ tracks[$0].maximum.factor ?? 0 })
        let sum: CGFloat = factors.reduce(0, +)
        let equalShare: CGFloat = sum < 1 ? space * (1 - sum) / CGFloat(affected.count) : 0
        for (index, factor): (Int, CGFloat) in zip(affected, factors) {
            result[index] = equalShare + space * factor / max(sum, 1)
        }
    }

    private static func share(_ space: CGFloat, _ indices: [Int], room: (Int) -> CGFloat, _ result: inout [Int: CGFloat]) -> CGFloat {
        guard space > 0, !indices.isEmpty else { return space }
        var remaining: CGFloat = space
        let ordered: [(index: Int, room: CGFloat)] = indices.map({ ($0, room($0)) }).sorted(by: { $0.room < $1.room })
        for (position, entry): (Int, (index: Int, room: CGFloat)) in ordered.enumerated() {
            let given: CGFloat = min(entry.room, remaining / CGFloat(ordered.count - position))
            result[entry.index, default: 0] += given
            remaining -= given
        }
        return remaining
    }

    // MARK: - Free space

    private var free: CGFloat {
        guard let length: CGFloat = space.length else { return space == .maxContent ? .infinity : 0 }
        return max(0, length - gaps(in: tracks.indices) - sizes.base.reduce(0, +))
    }

    // CSS Grid 1 §11.6
    private mutating func maximize() {
        let free: CGFloat = free
        guard free > 0 else { return }
        guard free.isFinite else {
            sizes.base = sizes.limit.indices.map({ sizes.limit[$0].isFinite ? sizes.limit[$0] : sizes.base[$0] })
            return
        }
        let growing: [Int] = tracks.indices.filter({ sizes.limit[$0].isFinite && sizes.limit[$0] > sizes.base[$0] })
        var increases: [Int: CGFloat] = [:]
        _ = Self.share(free, growing, room: { sizes.limit[$0] - sizes.base[$0] }, &increases)
        for (index, increase): (Int, CGFloat) in increases {
            sizes.base[index] += increase
        }
    }

    // CSS Grid 1 §11.7
    private mutating func expandFlexible(_ items: [GridTrackItem]) {
        let flexible: [Int] = tracks.indices.filter({ tracks[$0].maximum.factor != nil })
        guard !flexible.isEmpty, free > 0 else { return }
        var fraction: CGFloat = 0
        if let length: CGFloat = space.length {
            fraction = fractionSize(over: tracks.indices, filling: length)
        } else {
            for index: Int in flexible {
                fraction = max(fraction, sizes.base[index] / max(1, tracks[index].maximum.factor ?? 1))
            }
            for item: GridTrackItem in items where crossesFlexible(item) {
                fraction = max(fraction, fractionSize(over: item.tracks, filling: item.widths.maxContent))
            }
        }
        for index: Int in flexible {
            sizes.base[index] = max(sizes.base[index], fraction * (tracks[index].maximum.factor ?? 0))
        }
    }

    // CSS Grid 1 §11.7.1
    private func fractionSize(over range: Range<Int>, filling length: CGFloat) -> CGFloat {
        var flexible: [Int] = range.filter({ tracks[$0].maximum.factor != nil })
        var leftover: CGFloat = length - gaps(in: range)
        for index: Int in range where tracks[index].maximum.factor == nil {
            leftover -= sizes.base[index]
        }
        while true {
            let sum: CGFloat = flexible.reduce(0, { $0 + (tracks[$1].maximum.factor ?? 0) })
            let fraction: CGFloat = leftover / max(sum, 1)
            let tooBig: [Int] = flexible.filter({ fraction * (tracks[$0].maximum.factor ?? 0) < sizes.base[$0] })
            guard !tooBig.isEmpty else { return max(0, fraction) }
            leftover -= tooBig.reduce(0, { $0 + sizes.base[$1] })
            let dropped: Set<Int> = Set(tooBig)
            flexible.removeAll(where: { dropped.contains($0) })
        }
    }

    // CSS Grid 1 §11.8
    private mutating func stretch() {
        let free: CGFloat = free
        guard free > 0, free.isFinite else { return }
        let automatic: [Int] = tracks.indices.filter({ tracks[$0].maximum == .auto })
        for index: Int in automatic {
            sizes.base[index] += free / CGFloat(automatic.count)
        }
    }
}

// MARK: - Breadths

private extension TrackSize.Breadth {
    var pixels: CGFloat? {
        guard case .length(let length) = self else { return nil }
        return length.px
    }

    var factor: CGFloat? {
        guard case .fraction(let factor) = self else { return nil }
        return factor
    }

    var isIntrinsic: Bool {
        return self == .auto || self == .minContent || self == .maxContent
    }
}
