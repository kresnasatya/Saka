import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StylesheetReuseTests {
    @Test func domChangeReusesTheStylesheetLoadedWithThePage() async throws {
        let site: FakeSite = FakeSite()
        site.reply("/main.css", with: "p { color: red; }")
        site.reply(site.pagePath, with: """
            <html><head><link rel="stylesheet" href="/main.css"></head>
            <body><div id="bars"></div>
            <script>document.getElementById('bars').innerHTML = '<p>up</p>';</script>
            </body></html>
            """)

        try await PageSourceOverride.with(site.source) {
            let (browser, tab): (Browser, BrowserTab) = try await Self.open(site)
            defer { browser.stopAnimationTimer() }

            #expect(site.requests(for: "/main.css") == 1)
            #expect(Self.hasRule(tab, color: "red"))
        }
    }

    @Test func stylesheetInsertedByAScriptIsDownloadedOnce() async throws {
        let site: FakeSite = FakeSite()
        site.reply("/late.css", with: "p { color: teal; }")
        site.reply(site.pagePath, with: """
            <html><body><div id="head"></div><div id="bars"></div>
            <script>
            document.getElementById('head').innerHTML = '<link rel="stylesheet" href="/late.css">';
            document.getElementById('bars').innerHTML = '<p>up</p>';
            </script>
            </body></html>
            """)

        try await PageSourceOverride.with(site.source) {
            let (browser, tab): (Browser, BrowserTab) = try await Self.open(site)
            defer { browser.stopAnimationTimer() }

            #expect(site.requests(for: "/late.css") == 1)
            #expect(Self.hasRule(tab, color: "teal"))
        }
    }

    @Test func loadingThePageAgainDownloadsItsStylesheetsAgain() async throws {
        let site: FakeSite = FakeSite()
        site.reply("/late.css", with: "p { color: olive; }")
        site.reply(site.pagePath, with: """
            <html><body><div id="head"></div>
            <script>document.getElementById('head').innerHTML = '<link rel="stylesheet" href="/late.css">';</script>
            </body></html>
            """)

        try await PageSourceOverride.with(site.source) {
            let (browser, tab): (Browser, BrowserTab) = try await Self.open(site)
            defer { browser.stopAnimationTimer() }
            site.reply("/late.css", with: "p { color: purple; }")
            tab.load(site.url)
            try #require(await Self.pump({ site.requests(for: "/late.css") == 2 }))

            #expect(Self.hasRule(tab, color: "purple"))
            #expect(!Self.hasRule(tab, color: "olive"))
        }
    }

    private static func open(_ site: FakeSite) async throws -> (Browser, BrowserTab) {
        let browser: Browser = PageSourceOverride.browser()
        browser.usesAsyncLayout = false
        browser.resize(to: Size(width: 800, height: 600))
        browser.newTab(site.url)
        browser.pauseAnimationTimer()
        let tab: BrowserTab = try #require(browser.activeTab)
        try #require(await pump({ tab.isLoaded }))
        return (browser, tab)
    }

    private static func hasRule(_ tab: BrowserTab, color: String) -> Bool {
        tab.rootFrame.state.document.sheets.rules.contains(where: { (rule: RuleIndex.Rule) -> Bool in
            rule.2["color"] == color
        })
    }

    private static func pump(_ condition: () -> Bool) async -> Bool {
        let deadline: Date = Date().addingTimeInterval(10)
        while !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        return true
    }
}
