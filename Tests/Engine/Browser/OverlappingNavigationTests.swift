import Foundation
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
        let site: SlowSite = SlowSite(pages: Self.pages)
        try await PageSourceOverride.with({ (_: String, path: String) in await site.reply(path) }) {
            let browser: Browser = Browser(tracePath: NSTemporaryDirectory() + "overlap-\(UUID().uuidString).trace")
            browser.usesAsyncLayout = false
            browser.resize(to: Size(width: 400, height: 300))
            defer {
                site.release()
                browser.stopAnimationTimer()
            }
            browser.newTab(site.address("/"))
            browser.pauseAnimationTimer()
            let tab: BrowserTab = try #require(browser.activeTab)
            try #require(await ScriptedSite.wait({ tab.isLoaded && !tab.isLoading }))
            try await body(tab, site)
        }
    }

    private static func text(_ tab: BrowserTab) -> String {
        treeToList(tab.rootFrame.nodes)
            .filter({ $0.element?.tag == "p" })
            .flatMap({ treeToList($0) })
            .compactMap({ $0.text?.text })
            .joined()
    }
}

// MARK: - SlowSite

private final class SlowSite: @unchecked Sendable {
    private let host: String = "overlap-\(UUID().uuidString.lowercased()).example"
    private let pages: [String: String]
    private let lock: NSLock = NSLock()
    private var asked: Set<String> = []
    private var isReleased: Bool = false

    init(pages: [String: String]) {
        self.pages = pages
    }

    func address(_ path: String) -> WebURL {
        return WebURL("https://\(host)\(path)")
    }

    func wasAsked(_ path: String) -> Bool {
        return lock.withLock({ asked.contains(path) })
    }

    func release() {
        lock.withLock({ isReleased = true })
    }

    func reply(_ path: String) async -> (status: Int, headers: [String: String], content: String)? {
        guard let page: String = pages[path] else { return nil }
        lock.withLock({ _ = asked.insert(path) })
        while path.hasPrefix("/slow"), !lock.withLock({ isReleased }), !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return (200, ["content-type": path.hasSuffix(".js") ? "text/javascript" : "text/html"], page)
    }
}
