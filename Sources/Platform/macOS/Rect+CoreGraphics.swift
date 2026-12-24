import CoreGraphics
import Engine

// MARK: - Rect conversions

extension Rect {
    public init(cgRect: CGRect) {
        self.init(left: cgRect.minX, top: cgRect.minY, right: cgRect.maxX, bottom: cgRect.maxY)
    }

    public var cgRect: CGRect {
        CGRect(x: left, y: top, width: width, height: height)
    }
}
