import Foundation

public struct PresentedViewport {
    public let contentOffset: ContentOffset
    public let scale: ContentScale
    public let canvasColor: BrowserColor
    public let scrollbar: (frame: CGRect, color: BrowserColor)?

    public init(
        contentOffset: ContentOffset,
        scale: ContentScale,
        canvasColor: BrowserColor,
        scrollbar: (frame: CGRect, color: BrowserColor)?
    ) {
        self.contentOffset = contentOffset
        self.scale = scale
        self.canvasColor = canvasColor
        self.scrollbar = scrollbar
    }
}
