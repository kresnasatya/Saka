import Foundation

// MARK: - FlexLineSpace

struct FlexLineSpace {
    let length: CGFloat
    let gap: CGFloat
    let alignment: ContentAlignment
    let axis: FlexAxis

    // CSS Flexbox 1 §9.5: auto margins share the free space equally, and the line is aligned in what they leave.
    func starts(of lengths: [CGFloat], margins: [AutoMarginPair]) -> [CGFloat] {
        return zip(flowStarts(of: lengths, margins: margins.map({ axis.margins($0) })), lengths).map({ axis.place($0, $1, in: length) })
    }

    // CSS Flexbox 1 §9.4 and §9.6: lines without an alignment take equal parts of the free space.
    func lineSpans(of sizes: [CGFloat]) -> [AxisSpan] {
        let grows: Bool = alignment == .normal || alignment == .stretch
        let share: CGFloat = grows ? max(0, free(sizes)) / CGFloat(max(1, sizes.count)) : 0
        let grown: [CGFloat] = sizes.map({ $0 + share })
        return zip(flowStarts(of: grown, margins: Array(repeating: .none, count: grown.count)), grown).map({ AxisSpan(start: $0, length: $1) })
    }

    private func free(_ lengths: [CGFloat]) -> CGFloat {
        return length - lengths.reduce(gap * CGFloat(max(0, lengths.count - 1)), +)
    }

    private func flowStarts(of lengths: [CGFloat], margins: [AutoMarginPair]) -> [CGFloat] {
        let free: CGFloat = free(lengths)
        let marginCount: Int = margins.reduce(0, { $0 + ($1.start ? 1 : 0) + ($1.end ? 1 : 0) })
        let marginShare: CGFloat = marginCount > 0 ? max(0, free) / CGFloat(marginCount) : 0
        let spacing: ContentSpacing = axis.aligned(alignment)
            .spacing(of: marginShare > 0 ? 0 : free, between: lengths.count, isRightToLeft: axis.isMirrored)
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
