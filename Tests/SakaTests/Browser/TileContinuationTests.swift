import Foundation
import Testing

@testable import Engine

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
            let browser: Browser = Browser(tracePath: NSTemporaryDirectory() + "tiles-\(UUID().uuidString).trace")
            browser.usesAsyncLayout = false
            browser.resize(to: size)
            defer { browser.stopAnimationTimer() }
            browser.newTab(WebURL("https://tiles.example\(path)"))
            browser.pauseAnimationTimer()
            let tab: BrowserTab = try #require(browser.activeTab)
            #expect(await Self.wait({ tab.isLoaded }))

            browser.advanceFrame()

            #expect(await Self.wait({ browser.isRenderIdle }))
        }
    }

    private static func wait(_ condition: () -> Bool) async -> Bool {
        let deadline: Date = Date().addingTimeInterval(5)
        while !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return true
    }
}
