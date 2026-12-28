import Foundation
import Testing

@testable import Engine

// MARK: - ServedPage

@MainActor
enum ServedPage {
    static func open(_ server: LocalPageServer, _ body: (BrowserTab) async throws -> Void) async throws {
        let browser: Browser = Browser(tracePath: NSTemporaryDirectory() + "served-\(UUID().uuidString).trace")
        browser.usesAsyncLayout = false
        browser.resize(to: Size(width: 800, height: 600))
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL(try await server.start()))
        browser.pauseAnimationTimer()
        let tab: BrowserTab = try #require(browser.activeTab)
        try #require(await ScriptedSite.wait({ tab.isLoaded }))
        try await body(tab)
    }
}
