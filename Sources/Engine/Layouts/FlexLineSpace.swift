import Foundation

// MARK: - FlexLineSpace

struct FlexLineSpace {
    let length: CGFloat
    let gap: CGFloat
    let justify: ContentAlignment
    let isRightToLeft: Bool

    // CSS Flexbox 1 §9.5: auto margins share the free space equally, and the line is aligned in what they leave.
    func starts(of lengths: [CGFloat], margins: [AutoMarginPair]) -> [CGFloat] {
        let free: CGFloat = length - lengths.reduce(gap * CGFloat(max(0, lengths.count - 1)), +)
        let marginCount: Int = margins.reduce(0, { $0 + ($1.start ? 1 : 0) + ($1.end ? 1 : 0) })
        let marginShare: CGFloat = marginCount > 0 ? max(0, free) / CGFloat(marginCount) : 0
        let spacing: ContentSpacing = justify.spacing(of: marginShare > 0 ? 0 : free, between: lengths.count, isRightToLeft: isRightToLeft)
        var start: CGFloat = spacing.start
        var starts: [CGFloat] = []
        starts.reserveCapacity(lengths.count)
        for (length, margin): (CGFloat, AutoMarginPair) in zip(lengths, margins) {
            if margin.start { start += marginShare }
            starts.append(start)
            start += length + gap + spacing.between
            if margin.end { start += marginShare }
        }
        return starts
    }
}
