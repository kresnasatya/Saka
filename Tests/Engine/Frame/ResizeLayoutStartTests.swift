import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ResizeLayoutStartTests {
    @Test func resizeStartsThePassWithoutATick() async throws {
        let (browser, pagePath): (Browser, String) = try await Self.loadedBrowser(asyncLayout: true)
        defer { try? FileManager.default.removeItem(atPath: pagePath) }
        let frame: Frame = try #require(browser.activeTab?.rootFrame)

        browser.resize(to: Size(width: 500, height: 600), deferLayout: true)

        #expect(frame.isLayoutInFlight, "the pass waited for the animation tick")
        #expect(await ScriptedSite.wait({ !frame.isLayoutInFlight }))
        #expect(frame.installedLayoutSize.width == 500)
    }

    @Test func resizeDuringAPassLetsItFinish() async throws {
        let tracePath: String = NSTemporaryDirectory() + "resize-start-\(UUID().uuidString).trace"
        let (browser, pagePath): (Browser, String) = try await Self.loadedBrowser(
            asyncLayout: true,
            tracePath: tracePath
        )
        defer {
            try? FileManager.default.removeItem(atPath: pagePath)
            try? FileManager.default.removeItem(atPath: tracePath)
        }
        let frame: Frame = try #require(browser.activeTab?.rootFrame)

        browser.resize(to: Size(width: 500, height: 600), deferLayout: true)
        browser.resize(to: Size(width: 450, height: 600), deferLayout: true)
        #expect(await ScriptedSite.wait({ !frame.isLayoutInFlight }))
        #expect(frame.installedLayoutSize.width == 450)

        browser.stopAnimationTimer()
        let data: Data = try Data(contentsOf: URL(fileURLWithPath: tracePath))
        let root: [String: Any] = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let events: [[String: Any]] = try #require(root["traceEvents"] as? [[String: Any]])
        let superseded: [Int] = events
            .filter({ $0["name"] as? String == "layout.async.superseded" })
            .compactMap({ ($0["args"] as? [String: Any])?["width"] as? Int })
        #expect(superseded == [500], "the pass was not installed: \(superseded)")
    }

    @Test func syncLayoutResizeWaitsForTheTick() async throws {
        let (browser, pagePath): (Browser, String) = try await Self.loadedBrowser(asyncLayout: false)
        defer { try? FileManager.default.removeItem(atPath: pagePath) }
        let frame: Frame = try #require(browser.activeTab?.rootFrame)

        browser.resize(to: Size(width: 500, height: 600), deferLayout: true)
        #expect(frame.paintedLayoutSize.width == 800, "a synchronous layout ran inside the resize event")

        #expect(await ScriptedSite.wait({
            browser.advanceFrame()
            return frame.paintedLayoutSize.width == 500
        }))
    }

    // MARK: - Helpers

    private static func loadedBrowser(
        asyncLayout: Bool,
        tracePath: String? = nil
    ) async throws -> (Browser, String) {
        let pagePath: String = NSTemporaryDirectory() + "resize-start-\(UUID().uuidString).html"
        let html: String = (0..<20).map { (index: Int) -> String in
            "<p>Paragraph \(index) has words that wrap when the viewport is narrow.</p>"
        }.joined()
        try html.write(toFile: pagePath, atomically: true, encoding: .utf8)
        let browser: Browser = Browser(tracePath: tracePath)
        browser.usesAsyncLayout = asyncLayout
        browser.resize(to: Size(width: 800, height: 600))
        browser.newTab(WebURL("file://" + pagePath))
        browser.pauseAnimationTimer()
        try #require(await ScriptedSite.wait({ browser.activeTab?.isLoaded == true }))
        try #require(await browser.settle(untilWidth: 800 * browser.pageZoom))
        return (browser, pagePath)
    }
}
