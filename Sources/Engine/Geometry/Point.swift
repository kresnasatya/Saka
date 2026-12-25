import Foundation

// MARK: - Point
public struct Point: Hashable, Sendable {
    public var x: CGFloat
    public var y: CGFloat

    public static let zero: Point = Point(x: 0, y: 0)

    public init(x: CGFloat, y: CGFloat) {
        self.x = x
        self.y = y
    }
}
