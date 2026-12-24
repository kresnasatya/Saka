import Foundation

// MARK: - Size
public struct Size: Equatable, Sendable {
    public var width: CGFloat
    public var height: CGFloat

    public static let zero: Size = Size(width: 0, height: 0)

    public init(width: CGFloat, height: CGFloat) {
        self.width = width
        self.height = height
    }
}
