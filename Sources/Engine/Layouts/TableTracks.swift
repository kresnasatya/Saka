import Foundation

// MARK: - TableTracks

struct TableTracks: Equatable {
    let sizes: [CGFloat]
    let extent: CGFloat
    private let starts: [CGFloat]

    // There is one more gap than there are tracks: before the first, between them, and after the last.
    init(sizes: [CGFloat], gaps: [CGFloat]) {
        var starts: [CGFloat] = []
        starts.reserveCapacity(sizes.count)
        var position: CGFloat = gaps.first ?? 0
        for (index, size): (Int, CGFloat) in sizes.enumerated() {
            starts.append(position)
            position += size + gaps[index + 1]
        }
        self.sizes = sizes
        self.starts = starts
        self.extent = sizes.isEmpty ? 0 : max(0, position)
    }

    func start(of range: Range<Int>) -> CGFloat {
        return range.isEmpty ? 0 : starts[range.lowerBound]
    }

    func length(of range: Range<Int>) -> CGFloat {
        guard !range.isEmpty else { return 0 }
        let last: Int = range.upperBound - 1
        return starts[last] + sizes[last] - starts[range.lowerBound]
    }
}

// MARK: - Shares

extension Array where Element == CGFloat {
    // The tracks in the range get more room, each by its weight, or all the same without weights.
    mutating func share(_ amount: CGFloat, over tracks: [Int], by weights: [CGFloat]) {
        guard amount > 0, !tracks.isEmpty else { return }
        let total: CGFloat = tracks.reduce(0, { $0 + weights[$1] })
        for track: Int in tracks {
            self[track] += total > 0 ? amount * weights[track] / total : amount / CGFloat(tracks.count)
        }
    }
}
