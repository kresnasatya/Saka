import Foundation

// MARK: - GridTracks

struct GridTracks: Equatable {
    let sizes: [CGFloat]
    let gap: CGFloat
    private let starts: [CGFloat]

    init(sizes: [CGFloat], gap: CGFloat, start: CGFloat = 0) {
        self.sizes = sizes
        self.gap = gap
        var starts: [CGFloat] = []
        starts.reserveCapacity(sizes.count)
        var position: CGFloat = start
        for size: CGFloat in sizes {
            starts.append(position)
            position += size + gap
        }
        self.starts = starts
    }

    var total: CGFloat {
        return sizes.isEmpty ? 0 : length(of: 0..<sizes.count)
    }

    func start(of range: Range<Int>) -> CGFloat {
        return starts[range.lowerBound]
    }

    func length(of range: Range<Int>) -> CGFloat {
        let last: Int = range.upperBound - 1
        return starts[last] + sizes[last] - starts[range.lowerBound]
    }

    // CSS Grid 1 §10.5: the space between the tracks counts as a wider gap.
    func aligned(_ alignment: ContentAlignment, in length: CGFloat, isRightToLeft: Bool = false) -> GridTracks {
        guard !alignment.fills, !sizes.isEmpty else { return self }
        let spacing: ContentSpacing = alignment.spacing(of: length - total, between: sizes.count, isRightToLeft: isRightToLeft)
        return GridTracks(sizes: sizes, gap: gap + spacing.between, start: spacing.start)
    }

    // CSS Grid 1 §11.8: automatic tracks share the free space equally. Every row is automatic.
    func stretched(to length: CGFloat) -> GridTracks {
        let free: CGFloat = length - total
        guard free > 0, !sizes.isEmpty else { return self }
        let share: CGFloat = free / CGFloat(sizes.count)
        return GridTracks(sizes: sizes.map({ $0 + share }), gap: gap)
    }
}
