import Foundation

// MARK: - DisplayInfo

public struct DisplayInfo: Sendable {
    public var scale: CGFloat
    public var colorSpace: BrowserColorSpace
    public var size: Size
    public var availableSize: Size

    public init(
        scale: CGFloat = 2.0,
        colorSpace: BrowserColorSpace = .sRGB,
        size: Size = Size(width: WIDTH, height: HEIGHT),
        availableSize: Size? = nil
    ) {
        self.scale = scale
        self.colorSpace = colorSpace
        self.size = size
        self.availableSize = availableSize ?? size
    }
}
