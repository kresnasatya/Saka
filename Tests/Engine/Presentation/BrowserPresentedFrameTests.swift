import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct BrowserPresentedFrameTests {
    @Test func presentBeforeCompositeReportsTheShownLayoutWidth() async throws {
        let id: String = UUID().uuidString
        let tracePath: String = NSTemporaryDirectory() + "presented-frame-\(id).trace"
        let pagePath: String = NSTemporaryDirectory() + "presented-frame-\(id).html"
        defer {
            try? FileManager.default.removeItem(atPath: tracePath)
            try? FileManager.default.removeItem(atPath: pagePath)
        }
        let html: String = (0..<20).map { (index: Int) -> String in
            "<p>Paragraph \(index) has words that wrap when the viewport is narrow.</p>"
        }.joined()
        try html.write(toFile: pagePath, atomically: true, encoding: .utf8)

        let browser: Browser = Browser(tracePath: tracePath)
        defer { browser.stopAnimationTimer() }
        browser.usesAsyncLayout = false
        browser.resize(to: Size(width: 800, height: 600))
        browser.newTab(WebURL("file://" + pagePath))
        browser.pauseAnimationTimer()
        let zoom: CGFloat = browser.pageZoom

        #expect(await ScriptedSite.wait({ browser.activeTab?.isLoaded == true }))
        #expect(await browser.settle(untilWidth: 800 * zoom))

        browser.resize(to: Size(width: 500, height: 600))
        browser.advanceFrame()

        #expect(browser.activeTab?.rootFrame.paintedLayoutSize.width == 500)
        let (isDrawn, width): (Bool, CGFloat) = browser.frameLane.read({ (state: FrameLaneState) -> (Bool, CGFloat) in
            let shown: TabPresentation = state.tabs.current
            return (shown.render.signature?.revisions.paint == shown.display.revisions.paint, state.frame(0).displayedLayoutSize.width)
        })
        #expect(width == (isDrawn ? 500 : 800) * zoom)

        #expect(await browser.settle(untilWidth: 500 * zoom))
    }
}
