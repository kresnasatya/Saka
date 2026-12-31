import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct OverlappingNavigationTests {
    private static let pages: [String: String] = [
        "/": "<p>home</p>",
        "/slow": "<p>slow</p>",
        "/fast": "<p>fast</p>",
        "/old": #"<script src="/slow.js"></script><p>old</p>"#,
        "/new": #"<script src="/new.js"></script><p>new</p>"#,
        "/moves": "<script>location.href = '/fast'</script><p>moves</p>",
        "/slow.js": "window.ran = (window.ran || '') + 'old'",
        "/new.js": "window.ran = (window.ran || '') + 'new'",
    ]

    @Test func theNewestPageWinsWithoutWaitingForTheOldOne() async throws {
        try await open { tab, site in
            tab.load(site.address("/slow"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow") }))

            tab.load(site.address("/fast"))

            #expect(await ScriptedSite.wait({ Self.text(tab) == "fast" && !tab.isLoading }))
            #expect(tab.url.path == "/fast")
            #expect(!tab.hasVisited(site.address("/slow").toString()))
        }
    }

    @Test func theLastOfManyQuickClicksWins() async throws {
        try await open { tab, site in
            for path: String in ["/slow", "/fast", "/slow", "/slow", "/new"] {
                tab.load(site.address(path))
            }
            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(Self.text(tab) == "new")
            #expect(!tab.hasVisited(site.address("/fast").toString()))
        }
    }

    @Test func lateScriptsOfTheOldPageDoNotRunInTheNewOne() async throws {
        try await open { tab, site in
            tab.load(site.address("/old"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow.js") }))

            tab.load(site.address("/new"))
            site.release()

            #expect(await ScriptedSite.wait({ Self.text(tab) == "new" && !tab.isLoading }))
            #expect(tab.rootFrame.js.evaluate("window.ran") == "new")
        }
    }

    @Test func goingBackDropsThePageThatWasStillLoading() async throws {
        try await open { tab, site in
            tab.load(site.address("/slow"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow") }))

            tab.goBack()
            site.release()

            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(Self.text(tab) == "home")
            #expect(tab.url.path == "/")
        }
    }

    @Test func aNewerPageThatFailsLeavesTheCurrentPage() async throws {
        try await open { tab, site in
            tab.load(site.address("/slow"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow") }))

            tab.load(WebURL("http://127.0.0.1:1/"))
            site.release()

            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(Self.text(tab) == "home")
        }
    }

    @Test func aPageThatMovesOnWhileLoadingEndsAtTheNextPage() async throws {
        try await open { tab, site in
            tab.load(site.address("/moves"))
            #expect(await ScriptedSite.wait({ Self.text(tab) == "fast" && !tab.isLoading }))
        }
    }

    // MARK: - Helpers

    private func open(_ body: (BrowserTab, SlowSite) async throws -> Void) async throws {
        try await SlowSite.open(Self.pages, body)
    }

    private static func text(_ tab: BrowserTab) -> String {
        treeToList(tab.rootFrame.nodes)
            .filter({ $0.element?.tag == "p" })
            .flatMap({ treeToList($0) })
            .compactMap({ $0.text?.text })
            .joined()
    }
}
