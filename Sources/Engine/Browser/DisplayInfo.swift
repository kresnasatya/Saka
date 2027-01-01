import Foundation

// MARK: - DisplayInfo

public struct DisplayInfo: Sendable, Equatable {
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

extension DisplayInfo {
    public static func == (left: DisplayInfo, right: DisplayInfo) -> Bool {
        guard left.scale == right.scale, left.size == right.size, left.availableSize == right.availableSize else { return false }
        switch (left.colorSpace, right.colorSpace) {
        case (.sRGB, .sRGB): return true
        case (.display(let one), .display(let other)): return one === other
        default: return false
        }
    }
}
