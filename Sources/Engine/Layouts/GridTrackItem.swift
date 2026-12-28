import Foundation

// MARK: - GridTrackItem

struct GridTrackItem {
    let tracks: Range<Int>
    let widths: IntrinsicWidths
    let edges: CGFloat
    let minimum: Minimum

    init(tracks: Range<Int>, widths: IntrinsicWidths, edges: CGFloat = 0, minimum: Minimum = .content) {
        self.tracks = tracks
        self.widths = widths
        self.edges = edges
        self.minimum = minimum
    }

    // CSS Grid 1 §6.6: a scroll container has no smallest size of its own. An item with a size keeps
    // that size, one with a smallest size gets that, and any other item is as small as its content.
    enum Minimum {
        case content
        case size
        case written(CGFloat)
        case none
    }
}
