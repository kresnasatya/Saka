import Foundation

// MARK: - FlexLineSizer

// CSS Flexbox 1 §9.7: the widths of the items in one line. Items that reach a limit are frozen, and
// the rest share again.
struct FlexLineSizer {
    private let items: [FlexLineItem]
    private let room: CGFloat
    private let grows: Bool
    private var widths: [CGFloat]

    static func widths(of items: [FlexLineItem], in space: CGFloat, gap: CGFloat) -> [CGFloat] {
        guard !items.isEmpty else { return [] }
        let outside: CGFloat = items.reduce(gap * CGFloat(items.count - 1), { $0 + $1.outside })
        var sizer: FlexLineSizer = FlexLineSizer(items, room: space - outside)
        sizer.share()
        return sizer.widths
    }

    private init(_ items: [FlexLineItem], room: CGFloat) {
        self.items = items
        self.room = room
        self.widths = items.map({ $0.limits.clamp($0.base) })
        self.grows = widths.reduce(0, +) < room
    }

    private mutating func share() {
        var active: [Int] = items.indices.filter({ startsUnfrozen($0) })
        let initialFree: CGFloat = free(active)
        while !active.isEmpty {
            let found: [CGFloat] = proposals(active, space: spaceToShare(active, initialFree: initialFree))
            var violation: CGFloat = 0
            for (index, width): (Int, CGFloat) in zip(active, found) {
                widths[index] = items[index].limits.clamp(width)
                violation += widths[index] - width
            }
            guard violation != 0 else { return }
            active = zip(active, found).filter({ (index: Int, width: CGFloat) -> Bool in
                violation > 0 ? widths[index] <= width : widths[index] >= width
            }).map({ $0.0 })
        }
    }

    private func factor(_ index: Int) -> CGFloat {
        return grows ? items[index].factors.grow : items[index].factors.shrink
    }

    private func startsUnfrozen(_ index: Int) -> Bool {
        guard factor(index) > 0 else { return false }
        return grows ? items[index].base <= widths[index] : items[index].base >= widths[index]
    }

    private func free(_ active: [Int]) -> CGFloat {
        var used: CGFloat = widths.reduce(0, +)
        for index: Int in active { used += items[index].base - widths[index] }
        return room - used
    }

    // CSS Flexbox 1 §9.7: factors that add up to less than 1 take only that part of the space.
    private func spaceToShare(_ active: [Int], initialFree: CGFloat) -> CGFloat {
        let free: CGFloat = free(active)
        let sum: CGFloat = active.reduce(0, { $0 + factor($1) })
        guard sum < 1, abs(initialFree * sum) < abs(free) else { return free }
        return initialFree * sum
    }

    // CSS Flexbox 1 §9.7: shrinking is weighted by the base size, and growing is not.
    private func proposals(_ active: [Int], space: CGFloat) -> [CGFloat] {
        let largest: CGFloat = active.reduce(0, { max($0, factor($1)) })
        let weights: [CGFloat] = active.map({ (index: Int) -> CGFloat in
            factor(index) / largest * (grows ? 1 : items[index].base)
        })
        let total: CGFloat = weights.reduce(0, +)
        return zip(active, weights).map({ (index: Int, weight: CGFloat) -> CGFloat in
            total > 0 ? items[index].base + space * (weight / total) : items[index].base
        })
    }
}

// MARK: - FlexLineItem

struct FlexLineItem {
    let base: CGFloat
    let limits: SizeLimits
    let outside: CGFloat
    let factors: FlexStyle.Flexibility
}
