import Foundation

// MARK: - RenderFacts

struct RenderFacts {
    let viewport: Size
    let flags: RenderFlags
    let trace: RenderTrace
}

// MARK: - RenderFlags

struct RenderFlags: OptionSet, Sendable {
    let rawValue: Int

    static let treeDirty: RenderFlags = RenderFlags(rawValue: 1)
    static let forced: RenderFlags = RenderFlags(rawValue: 2)
    static let geometryPending: RenderFlags = RenderFlags(rawValue: 4)
    static let viewportStyle: RenderFlags = RenderFlags(rawValue: 8)
    static let onLane: RenderFlags = RenderFlags(rawValue: 16)
}

// MARK: - RenderTrace

struct RenderTrace {
    let measure: MeasureTime?
    let frame: Int?
}
