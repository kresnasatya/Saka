import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PageVisibilityTests {
    private static let watch: String = "var seen = []; document.addEventListener('visibilitychange', function (event) { seen.push(document.visibilityState + document.hidden + event.bubbles + event.isTrusted); });"

    @Test func aTabInTheBackgroundIsHidden() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            let browser: Browser = try #require(tab.browser)
            js.run(script: "test", code: Self.watch + "seen.push(document.visibilityState + document.hidden)")
            browser.newTab(tab.url)
            #expect(js.evaluate("seen.join()") == "visiblefalse,hiddentruetruetrue")
            browser.selectTab(tab)
            #expect(js.evaluate("seen.length + seen[2]") == "3visiblefalsetruetrue")
        }
    }

    @Test func aCoveredWindowIsHidden() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            let browser: Browser = try #require(tab.browser)
            js.run(script: "test", code: Self.watch)
            browser.isWindowVisible = false
            browser.isWindowVisible = false
            browser.isWindowVisible = true
            #expect(js.evaluate("seen.join()") == "hiddentruetruetrue,visiblefalsetruetrue")
        }
    }
}
