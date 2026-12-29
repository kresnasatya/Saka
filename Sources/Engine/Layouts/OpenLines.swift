import Foundation

// MARK: - OpenLines

struct OpenLines {
    let depth: Int
    let spans: LineSpans
    var placement: InlinePlacement
    private(set) var next: Int = 0

    init(depth: Int, spans: LineSpans, placement: InlinePlacement) {
        self.depth = depth
        self.spans = spans
        self.placement = placement
    }

    var last: Int? {
        return next > 0 ? next - 1 : nil
    }

    mutating func popIndex(below count: Int) -> Int? {
        guard next < count else { return nil }
        defer { next += 1 }
        return next
    }
}

// MARK: - Parts

struct LineSpans {
    let visit: ProfileSpan
    let place: ProfileSpan
    let items: ProfileSpan
}
