import Foundation

public struct RasterTarget: Sendable {
    public let scale: CGFloat
    public let colorSpace: BrowserColorSpace

    public init(scale: CGFloat, colorSpace: BrowserColorSpace = .sRGB) {
        self.scale = scale
        self.colorSpace = colorSpace
    }
}
