import Foundation

// MARK: - ShownLayer

public struct ShownLayer {
    private static let framePixelTolerance: CGFloat = 0.001
    public let image: AnyObject?
    public let frame: Rect
    public let scale: CGFloat
    public let isVisibleWithoutEffect: Bool

    public init(image: AnyObject?, frame: Rect, scale: CGFloat, isVisibleWithoutEffect: Bool) {
        self.image = image
        self.frame = frame
        self.scale = scale
        self.isVisibleWithoutEffect = isVisibleWithoutEffect
    }

    public func canStay(for placed: LayerPlacement, scale stagedScale: CGFloat) -> Bool {
        guard isVisibleWithoutEffect, placed.effect == nil, let image else { return false }
        return image === placed.image.nativeImage && scale == stagedScale && covers(placed.frame)
    }

    private func covers(_ other: Rect) -> Bool {
        let tolerance: CGFloat = Self.framePixelTolerance / scale
        return abs(frame.left - other.left) < tolerance
            && abs(frame.top - other.top) < tolerance
            && abs(frame.right - other.right) < tolerance
            && abs(frame.bottom - other.bottom) < tolerance
    }
}
