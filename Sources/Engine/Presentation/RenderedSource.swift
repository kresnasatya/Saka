import Foundation

public struct RenderedSource: Equatable, Sendable {
    public var generation: UInt64 = 0
    public var layoutSize: CGSize = .zero

    init(generation: UInt64 = 0, layoutSize: CGSize = .zero) {
        self.generation = generation
        self.layoutSize = layoutSize
    }
}
