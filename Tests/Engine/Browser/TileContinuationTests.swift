import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TileContinuationTests {
    @Test func aWindowWithMoreTilesThanOnePassAllowsStillSettles() async throws {
        let size: Size = Size(width: 1100, height: 5000)
        let tiles: CGFloat = (size.width / RasterLayer.tileSize) * (size.height / RasterLayer.tileSize)
        try #require(tiles > CGFloat(RasterLayer.rasterCapPerComposite))
        let path: String = "/tall-\(UUID().uuidString)"
        let html: String = #"<body style="background-color: #eee">"#
            + String(repeating: "<p>a line of a long page</p>", count: 600)

        try await PageSourceOverride.with({ (_: String, requested: String) in
            requested == path ? (200, ["content-type": "text/html"], html) : nil
        }) {
            let browser: Browser = PageSourceOverride.browser(tracePath: NSTemporaryDirectory() + "tiles-\(UUID().uuidString).trace")
            browser.usesAsyncLayout = false
            browser.resize(to: size)
            defer { browser.stopAnimationTimer() }
            browser.newTab(WebURL("https://tiles.example\(path)"))
            browser.pauseAnimationTimer()
            let tab: BrowserTab = try #require(browser.activeTab)
            #expect(await ScriptedSite.wait({ tab.isLoaded }))

            browser.advanceFrame()

            #expect(await ScriptedSite.wait({ browser.isRenderIdle }))
        }
    }
}
