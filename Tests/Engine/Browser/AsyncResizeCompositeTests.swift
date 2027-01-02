import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AsyncResizeCompositeTests {
    @Test func finishedPassReachesTheTiles() async throws {
        let (browser, pagePath): (Browser, String) = try await Self.loadedBrowser()
        defer {
            browser.stopAnimationTimer()
            try? FileManager.default.removeItem(atPath: pagePath)
        }
        let frame: Frame = try #require(browser.activeTab?.rootFrame)
        try #require(Self.widestText(browser.drawList) > 500, "the page does not reach past 500 px at 800")

        browser.resize(to: Size(width: 500, height: 600), deferLayout: true)
        #expect(await ScriptedSite.wait({ !frame.isLayoutInFlight }))
        #expect(await browser.settle(untilWidth: 500 * browser.pageZoom))

        let widest: CGFloat = Self.widestText(browser.drawList)
        #expect(widest <= frame.paintedLayoutSize.width, "the tiles still show an older layout: text reaches \(widest) in a \(frame.paintedLayoutSize.width) px layout")
    }

    @Test func passSupersededByADragReachesTheTiles() async throws {
        let (browser, pagePath): (Browser, String) = try await Self.loadedBrowser()
        defer {
            browser.stopAnimationTimer()
            try? FileManager.default.removeItem(atPath: pagePath)
        }
        let frame: Frame = try #require(browser.activeTab?.rootFrame)

        browser.resize(to: Size(width: 600, height: 600), deferLayout: true)
        browser.resize(to: Size(width: 450, height: 600), deferLayout: true)
        #expect(await ScriptedSite.wait({ !frame.isLayoutInFlight }))
        #expect(await browser.settle(untilWidth: 450 * browser.pageZoom))

        let widest: CGFloat = Self.widestText(browser.drawList)
        #expect(widest <= frame.paintedLayoutSize.width, "the tiles still show an older layout: text reaches \(widest) in a \(frame.paintedLayoutSize.width) px layout")
    }

    // MARK: - Helpers

    private static func widestText(_ drawList: [DisplayOp]) -> CGFloat {
        var widest: CGFloat = 0
        for op in drawList {
            guard case .compositedLayer(let layer, _, _, _) = op else { continue }
            for item in layer.content.items {
                guard case .text(_, _, _, let rect) = item else { continue }
                widest = max(widest, rect.right)
            }
        }
        return widest
    }

    private static func loadedBrowser() async throws -> (Browser, String) {
        let pagePath: String = NSTemporaryDirectory() + "resize-composite-\(UUID().uuidString).html"
        let html: String = (0..<20).map { (index: Int) -> String in
            "<p>Paragraph \(index) has enough words to fill a wide line and wrap into several lines when the window gets narrow.</p>"
        }.joined()
        try html.write(toFile: pagePath, atomically: true, encoding: .utf8)
        let browser: Browser = Browser()
        browser.usesAsyncLayout = true
        browser.resize(to: Size(width: 800, height: 600))
        browser.newTab(WebURL("file://" + pagePath))
        browser.pauseAnimationTimer()
        try #require(await ScriptedSite.wait({ browser.activeTab?.isLoaded == true }))
        try #require(await browser.settle(untilWidth: 800 * browser.pageZoom))
        try #require(browser.activeTab?.rootFrame).runAnimationFrame()
        return (browser, pagePath)
    }
}
