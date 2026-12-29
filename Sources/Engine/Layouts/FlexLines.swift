import Foundation

// MARK: - FlexLines

struct FlexLines {
    let items: [LayoutID]
    let ranges: [Range<Int>]

    func line(of index: Int) -> Int {
        var low: Int = 0
        var high: Int = ranges.count - 1
        while low < high {
            let middle: Int = (low + high) / 2
            if ranges[middle].upperBound > index {
                high = middle
            } else {
                low = middle + 1
            }
        }
        return low
    }

    private static let rounding: CGFloat = 0.001

    // CSS Flexbox 1 §9.3: a line takes the items that fit, and at least one.
    static func ranges(of lengths: [CGFloat], in space: CGFloat, gap: CGFloat) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var first: Int = 0
        var used: CGFloat = 0
        for (index, length): (Int, CGFloat) in lengths.enumerated() {
            if index > first, used + gap + length > space + rounding {
                ranges.append(first..<index)
                first = index
            }
            used = index == first ? length : used + gap + length
        }
        if first < lengths.count { ranges.append(first..<lengths.count) }
        return ranges
    }
}
