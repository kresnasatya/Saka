import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct IndependentLoadsTests {
    @Test func aBackgroundImageDoesNotHoldUpAnotherTab() async throws {
        try await openWithHeldImage { tab, site in
            try await Self.expectAnotherTabOpens(beside: tab, site)
            #expect(tab.isLoading)
        }
    }

    @Test func aStylesheetDoesNotHoldUpAnotherTab() async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            tab.load(site.address("/styled"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow.css") }))

            try await Self.expectAnotherTabOpens(beside: tab, site)
            #expect(tab.isLoading)
        }
    }

    @Test func aBackgroundImageDoesNotHoldUpTheNextPage() async throws {
        try await openWithHeldImage { tab, site in
            tab.load(site.address("/fast"))

            #expect(await ScriptedSite.wait({ Self.text(tab.rootFrame) == "fast" && !tab.isLoading }))
        }
    }

    @Test func anIframeDoesNotHoldUpTheOneAfterIt() async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            tab.load(site.address("/framed"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow") }))

            #expect(await ScriptedSite.wait({ Self.text(Self.frame("b", in: tab)) == "fast" }))
            #expect(Self.text(Self.frame("a", in: tab)) == "")
        }
    }

    @Test func iframesThatAnswerInTheWrongOrderKeepTheirOwnPages() async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            tab.load(site.address("/framed"))
            try #require(await ScriptedSite.wait({ tab.url.path == "/framed" && tab.rootFrame.js.evaluate("log.join()") == "b" }))

            site.release()

            #expect(await ScriptedSite.wait({ !tab.isLoading && tab.rootFrame.js.evaluate("log.join()") == "b,a" }))
            #expect(Self.text(Self.frame("a", in: tab)) == "slow")
            #expect(Self.text(Self.frame("b", in: tab)) == "fast")
        }
    }

    // MARK: - Helpers

    private static let pages: [String: String] = [
        "/": "<p>home</p>",
        "/slow": "<p>slow</p>",
        "/fast": "<p>fast</p>",
        "/styled": "<link rel=stylesheet href=/slow.css><p>styled</p>",
        "/slow.css": "p { color: red }",
        "/framed": """
            <iframe id=a src=/slow></iframe><iframe id=b src=/fast></iframe>
            <script>
            var log = [];
            ['a', 'b'].forEach(function (id) { document.getElementById(id).addEventListener('load', function () { log.push(id); }); });
            </script>
            """,
    ]

    private func openWithHeldImage(_ body: (BrowserTab, SlowSite) async throws -> Void) async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .held)
        defer { server.stop() }
        let address: String = try await server.start()
        let pictured: String = "<p style=\"background-image: url(\(address))\">home</p>"
        try await SlowSite.open(Self.pages.merging(["/": pictured], uniquingKeysWith: { _, new in new })) { tab, site in
            try #require(await ScriptedSite.wait({
                tab.browser?.advanceFrame()
                return server.requests.count == 1
            }))
            try await body(tab, site)
        }
    }

    private static func expectAnotherTabOpens(beside tab: BrowserTab, _ site: SlowSite) async throws {
        let browser: Browser = try #require(tab.browser)
        browser.newTab(site.address("/fast"))
        browser.pauseAnimationTimer()
        let other: BrowserTab = try #require(browser.activeTab)
        try #require(other !== tab)
        #expect(await ScriptedSite.wait({ text(other.rootFrame) == "fast" && !other.isLoading }))
    }

    private static func frame(_ id: String, in tab: BrowserTab) -> Frame? {
        return tab.allFrames.first(where: { (frame: Frame) -> Bool in
            frame.frameElement.flatMap({ tab.rootFrame.dom.attribute("id", of: $0) }) == id
        })
    }

    private static func text(_ frame: Frame?) -> String {
        guard let frame: Frame else { return "" }
        return treeToList(frame.nodes).compactMap({ $0.text?.text }).joined()
    }
}
