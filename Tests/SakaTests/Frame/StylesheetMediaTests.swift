import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct StylesheetMediaTests {
    // MARK: - Applying

    @Test(arguments: [
        ("print", "red"), ("screen", "blue"), ("all", "blue"), ("", "blue"), ("(min-width: 900px)", "red"), ("(min-width: 700px)", "blue"),
        ("print, screen", "blue"), ("not print", "blue"), ("nonsense(", "red"),
    ])
    func theMediaAttributeDecides(media: String, expected: String) async throws {
        let head: String = "<style>p { color: red }</style>"
        #expect(try await color(head: head + "<style media=\"\(media)\">p { color: blue }</style>") == BrowserColor.parse(expected))
        #expect(
            try await color(head: "<link rel=\"stylesheet\" href=\"/base.css\"><link rel=\"stylesheet\" href=\"/a.css\" media=\"\(media)\">")
                == BrowserColor.parse(expected)
        )
    }

    @Test func aRuleInsideMustMatchBoth() async throws {
        let head: String = "<style>p { color: red }</style><style media=\"(min-width: 700px)\">"

        #expect(try await color(head: head + "@media (max-width: 900px) { p { color: blue } }</style>") == BrowserColor.parse("blue"))
        #expect(try await color(head: head + "@media (max-width: 750px) { p { color: blue } }</style>") == BrowserColor.parse("red"))
    }

    @Test func sheetsApplyInDocumentOrder() async throws {
        #expect(try await color(head: "<style>p { color: red }</style><link rel=\"stylesheet\" href=\"/a.css\">") == BrowserColor.parse("blue"))
        #expect(try await color(head: "<link rel=\"stylesheet\" href=\"/a.css\"><style>p { color: red }</style>") == BrowserColor.parse("red"))
    }

    @Test func aResizeTurnsTheSheetOn() async throws {
        try await withPage(head: "<style>p { color: red }</style><style media=\"(max-width: 500px)\">p { color: blue }</style>") { tab in
            #expect(Self.color(tab) == BrowserColor.parse("red"))

            tab.rootFrame.setViewport(width: 400, height: 600)
            tab.rootFrame.setNeedsViewportResize()

            #expect(Self.color(tab) == BrowserColor.parse("blue"))
        }
    }

    // MARK: - Loading without blocking

    @Test(arguments: [
        "this.media='all'", "this.onload=null;this.media='all'", "this.setAttribute('media', 'all')", "if (this.media != 'all') this.media = 'all'",
    ])
    func aPrintSheetSwitchesItselfOnWhenLoaded(onload: String) async throws {
        let link: String = "<link rel=\"stylesheet\" href=\"/a.css\" media=\"print\" onload=\"\(onload)\">"

        let base: String = "<link rel=\"stylesheet\" href=\"/base.css\">"

        #expect(try await color(head: base + link) == BrowserColor.parse("blue"))
    }

    @Test func aSheetAddedByAScriptSwitchesItselfOnToo() async throws {
        let script: String = """
            <div id="late"></div><script>
            var link = document.createElement('link');
            link.setAttribute('rel', 'stylesheet');
            link.setAttribute('href', '/a.css');
            link.media = 'print';
            link.onload = function () { link.media = 'all'; };
            document.getElementById('late').appendChild(link);
            </script>
            """

        try await withPage(body: script) { tab in
            let switched: Bool = await Self.wait({ Self.color(tab) == BrowserColor.parse("blue") })
            #expect(switched)
        }
    }

    @Test func loadFiresOnceAndOnlyOnTheLink() async throws {
        let head: String = """
            <script>var loads = 0; var body = 0;</script>
            <link rel="stylesheet" href="/a.css" onload="loads += 1; this.media = 'print'; this.media = 'all';">
            <link rel="stylesheet" href="/missing.css" onload="loads += 100">
            """

        try await withPage(head: head, bodyAttributes: "onload=\"body += 1\"") { tab in
            try? await Task.sleep(nanoseconds: 30_000_000)
            #expect(tab.rootFrame.js.evaluate("loads") == 1)
            #expect(tab.rootFrame.js.evaluate("body") == 0)
        }
    }

    @Test func changingMediaLaterDoesNotDownloadAgain() async throws {
        try await withPage(head: "<link id=\"sheet\" rel=\"stylesheet\" href=\"/a.css\" media=\"print\">") { tab in
            #expect(Self.color(tab) != BrowserColor.parse("blue"))

            tab.rootFrame.js.run(script: "on", code: "document.getElementById('sheet').media = 'screen'")
            #expect(Self.color(tab) == BrowserColor.parse("blue"))

            tab.rootFrame.js.run(script: "off", code: "document.getElementById('sheet').setAttribute('media', 'print')")
            #expect(Self.color(tab) != BrowserColor.parse("blue"))
            #expect(Self.lastSite?.requests(for: "/a.css") == 1)
        }
    }

    @Test func mediaReflectsTheAttribute() async throws {
        try await withPage(head: "<link id=\"sheet\" rel=\"stylesheet\" href=\"/a.css\" media=\"print\">") { tab in
            #expect(tab.rootFrame.js.evaluate("document.getElementById('sheet').media") == "print")
        }
    }

    // MARK: - Helpers

    private static var lastSite: FakeSite?

    private func color(head: String) async throws -> BrowserColor {
        var result: BrowserColor? = nil
        try await withPage(head: head) { tab in result = Self.color(tab) }
        return try #require(result)
    }

    private static func color(_ tab: BrowserTab) -> BrowserColor? {
        tab.rootFrame.render()
        let elements: [ElementRef] = treeToList(tab.rootFrame.nodes).compactMap({ $0.element })
        return elements.first(where: { $0.tag == "p" })?.style.computed.text.color
    }

    private func withPage(
        head: String = "", body: String = "", bodyAttributes: String = "", _ check: (BrowserTab) async throws -> Void
    ) async throws {
        let site: FakeSite = FakeSite()
        site.reply("/base.css", with: "p { color: red }")
        site.reply("/a.css", with: "p { color: blue }")
        site.reply(site.pagePath, with: "<html><head>\(head)</head><body \(bodyAttributes)><p>text</p>\(body)</body></html>")
        Self.lastSite = site
        try await PageSourceOverride.with(site.source) {
            let browser: Browser = Browser(tracePath: NSTemporaryDirectory() + "media-\(UUID().uuidString).trace")
            browser.usesAsyncLayout = false
            browser.resize(to: Size(width: 800, height: 600))
            defer { browser.stopAnimationTimer() }
            browser.newTab(site.url)
            browser.pauseAnimationTimer()
            let tab: BrowserTab = try #require(browser.activeTab)
            try #require(await Self.wait({ tab.isLoaded }))
            try await check(tab)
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
