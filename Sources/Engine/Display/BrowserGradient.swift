import Foundation

// MARK: - BrowserGradient

public struct BrowserGradient: Sendable {
    package enum Shape: Sendable {
        case linear(start: Point, end: Point)
        case radial(start: Point, startRadius: CGFloat, end: Point, endRadius: CGFloat)
    }

    package struct Stop: Sendable {
        package let offset: CGFloat
        package let color: BrowserColor
    }

    package let shape: Shape
    package let stops: [Stop]
}
