import Foundation

public struct RenderedSource: Equatable, Sendable {
    public var generation: UInt64 = 0
    public var layoutSize: Size = .zero

    init(generation: UInt64 = 0, layoutSize: Size = .zero) {
        self.generation = generation
        self.layoutSize = layoutSize
    }
}
