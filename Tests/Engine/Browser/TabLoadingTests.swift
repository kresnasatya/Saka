import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TabLoadingTests {
    @Test func tabKeepsLoadingUntilNestedFramesAreDone() async throws {
        let pages: [String: String] = [
            "/": #"<iframe src="/middle"></iframe>"#,
            "/middle": #"<iframe src="/inner"></iframe>"#,
            "/inner": "<title>inner</title>",
        ]
        try await Self.withTab(pages: pages, slow: "/inner", { tab in
            #expect(tab.isLoading)
            #expect(await Self.wait({ tab.isLoaded }))
            #expect(tab.isLoading, "the page is ready but its frames are not")

            #expect(await Self.wait({ !tab.isLoading }))
            #expect(tab.allFrames.count == 3)
            #expect(tab.allFrames.allSatisfy({ $0.loaded }))
        })
    }

    @Test func frameThatFailsToLoadDoesNotKeepTheTabLoading() async throws {
        let pages: [String: String] = ["/": #"<iframe src="http://127.0.0.1:1/gone"></iframe><p>x</p>"#]
        try await Self.withTab(pages: pages, slow: nil, { tab in
            #expect(await Self.wait({ !tab.isLoading }))
            #expect(tab.isLoaded)
            #expect(tab.allFrames.contains(where: { !$0.loaded }))
        })
    }

    @Test func pageThatFailsToLoadStopsLoading() async throws {
        try await Self.withTab(pages: [:], slow: nil, address: "http://127.0.0.1:1/", { tab in
            #expect(tab.isLoading)
            #expect(await Self.wait({ !tab.isLoading }))
            #expect(!tab.isLoaded)
        })
    }

    @Test(arguments: [
        #"<div style="background-image: url(http://127.0.0.1:1/a.png)">x</div>"#,
        #"<img loading="lazy" src="http://127.0.0.1:1/a.png">"#,
    ])
    func imagesFoundWhileRenderingCountAsLoading(html: String) async throws {
        try await Self.withTab(pages: ["/": html], slow: nil, { tab in
            #expect(await Self.wait({ !tab.isLoading }))
            tab.browser?.advanceFrame()
            #expect(tab.isLoading)
            #expect(await Self.wait({ !tab.isLoading }))
        })
    }

    // MARK: - Helpers

    private static func makeBrowser() -> Browser {
        let browser: Browser = PageSourceOverride.browser(tracePath: NSTemporaryDirectory() + "loading-\(UUID().uuidString).trace")
        browser.usesAsyncLayout = false
        browser.resize(to: Size(width: 400, height: 300))
        return browser
    }

    private static func withTab(
        pages: [String: String],
        slow: String?,
        address: String = "https://loading-\(UUID().uuidString.lowercased()).example/",
        _ body: @MainActor (BrowserTab) async throws -> Void
    ) async throws {
        try await PageSourceOverride.with({ (_: String, path: String) in
            guard let page: String = pages[path] else { return nil }
            if path == slow { try? await Task.sleep(nanoseconds: 200_000_000) }
            return (200, ["content-type": "text/html"], page)
        }) {
            let browser: Browser = makeBrowser()
            defer { browser.stopAnimationTimer() }
            browser.newTab(WebURL(address))
            browser.pauseAnimationTimer()
            try await body(try #require(browser.activeTab))
        }
    }

    private static func wait(_ condition: () -> Bool) async -> Bool {
        let deadline: Date = Date().addingTimeInterval(10)
        while !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return true
    }
}
