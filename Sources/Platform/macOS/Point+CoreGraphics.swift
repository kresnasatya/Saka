import CoreGraphics
import Engine

// MARK: - Point conversions

extension Point {
    var cgPoint: CGPoint {
        CGPoint(x: x, y: y)
    }
}
