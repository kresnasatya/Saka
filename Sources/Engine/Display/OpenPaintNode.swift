import Foundation

// MARK: - OpenPaintNode

struct OpenPaintNode {
    let place: PaintPlace
    let closing: PaintClosing?
    var contents: OpenPaintContents
}

// MARK: - Helpers

struct PaintPlace {
    let frame: Int
    let index: Int
}

struct PaintClosing {
    let start: Int
    let scopes: [OpenScope]
}

struct OpenPaintContents {
    let scope: PaintContentScope
    var session: PaintSession
    var children: PaintChildren

    static func none(session: PaintSession) -> OpenPaintContents {
        return OpenPaintContents(scope: .none, session: session, children: PaintChildren(frame: 0, order: []))
    }
}

enum PaintContentScope {
    case none
    case effect
    case iframe
}

struct PaintChildren {
    let frame: Int
    let order: [Int]
    private var next: Int = 0

    var isEmpty: Bool { order.isEmpty }

    init(frame: Int, order: [Int]) {
        self.frame = frame
        self.order = order
    }

    mutating func popNext() -> PaintPlace? {
        guard next < order.count else { return nil }
        defer { next += 1 }
        return PaintPlace(frame: frame, index: order[next])
    }
}
