import Foundation

// MARK: - BrowserGradient

public struct BrowserGradient: Sendable {
    enum Shape: Sendable {
        case linear(start: Point, end: Point)
        case radial(start: Point, startRadius: CGFloat, end: Point, endRadius: CGFloat)
    }

    struct Stop: Sendable {
        let offset: CGFloat
        let color: BrowserColor
    }

    let shape: Shape
    let stops: [Stop]
}
