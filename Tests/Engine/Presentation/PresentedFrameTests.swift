import Foundation
import Testing

@testable import Engine

@Suite
struct PresentedFrameTests {

    @Test func displayedLayoutSizeIncludesPageZoom() {
        let frame: PresentedFrame = PresentedFrame(
            content: RenderedContent(
                source: RenderedSource(layoutSize: Size(width: 500, height: 300))
            ),
            viewport: PresentedViewport(
                contentOffset: ContentOffset(scroll: 0),
                scale: ContentScale(display: 2, page: 2),
                canvasColor: BrowserColor(cssName: "white"),
                scrollbar: nil
            )
        )

        #expect(frame.displayedLayoutSize == Size(width: 1000, height: 600))
    }
}
