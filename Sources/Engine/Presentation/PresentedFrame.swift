import Foundation

public struct PresentedFrame {
    public let revision: PresentedRevision
    public let frameID: Int
    public let content: RenderedContent
    public let viewport: PresentedViewport

    public var displayedLayoutSize: Size {
        let layoutSize: Size = content.source.layoutSize
        return Size(
            width: layoutSize.width * viewport.scale.page,
            height: layoutSize.height * viewport.scale.page
        )
    }

    public init(
        revision: PresentedRevision = PresentedRevision(content: 0, sequence: 0),
        frameID: Int = 0,
        content: RenderedContent,
        viewport: PresentedViewport
    ) {
        self.revision = revision
        self.frameID = frameID
        self.content = content
        self.viewport = viewport
    }
}
