import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TabCloseTests {

    @Test func closingTheActiveTabShowsTheTabToItsRight() throws {
        let browser: Browser = Self.browser(tabCount: 3)
        let first: BrowserTab = browser.tabs[0]
        let middle: BrowserTab = browser.tabs[1]
        let last: BrowserTab = browser.tabs[2]
        browser.selectTab(middle)

        browser.closeTab(middle)

        #expect(browser.tabs.count == 2)
        #expect(browser.tabs.first === first)
        #expect(browser.activeTab === last)
    }

    @Test func closingTheRightmostActiveTabShowsTheTabToItsLeft() throws {
        let browser: Browser = Self.browser(tabCount: 3)
        let middle: BrowserTab = browser.tabs[1]
        let last: BrowserTab = browser.tabs[2]
        #expect(browser.activeTab === last)

        browser.closeTab(last)

        #expect(browser.tabs.count == 2)
        #expect(browser.activeTab === middle)
    }

    @Test func closingABackgroundTabKeepsTheCurrentTab() throws {
        let browser: Browser = Self.browser(tabCount: 3)
        let first: BrowserTab = browser.tabs[0]
        let last: BrowserTab = browser.tabs[2]

        browser.closeTab(first)

        #expect(browser.tabs.count == 2)
        #expect(!browser.tabs.contains(where: { $0 === first }))
        #expect(browser.activeTab === last)
    }

    @Test func closingTheLastTabLeavesNothingOnScreen() throws {
        let browser: Browser = Self.browser(tabCount: 1)
        let only: BrowserTab = try #require(browser.activeTab)
        var presented: PresentedFrame? = nil
        browser.onPresent = { (frame: PresentedFrame) in presented = frame }

        browser.closeTab(only)

        #expect(browser.tabs.isEmpty)
        #expect(browser.activeTab == nil)
        #expect(browser.cursor == .auto)
        #expect(presented?.content.image == nil)
    }

    @Test func closingATabTwiceClosesOnlyThatTab() throws {
        let browser: Browser = Self.browser(tabCount: 3)
        let first: BrowserTab = browser.tabs[0]
        let last: BrowserTab = browser.tabs[2]
        browser.closeTab(first)

        browser.closeTab(first)

        #expect(browser.tabs.count == 2)
        #expect(browser.activeTab === last)
    }

    @Test func aClosedTabIsFreed() async throws {
        let browser: Browser = Self.browser(tabCount: 2)
        weak var closed: BrowserTab? = browser.tabs[1]
        #expect(await Self.pump({ closed?.isLoaded == true }))

        browser.closeTab(try #require(closed))

        #expect(await Self.pump({ closed == nil }))
    }

    // MARK: - A page that is still loading

    @Test func aClosedTabLoadsNoMore() async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            let browser: Browser = try #require(tab.browser)
            tab.load(site.address("/slow"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow") }))

            browser.closeTab(tab)
            site.release()

            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(!site.wasAsked("/late.css"))
            #expect(!site.wasAsked("/late.js"))
            #expect(tab.url.path == "/")
            #expect(tab.rootFrame.js.evaluate("typeof window.ran") == "undefined")
        }
    }

    @Test func aTabClosedBetweenItsFilesRunsNoScripts() async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            let browser: Browser = try #require(tab.browser)
            tab.load(site.address("/styled"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow.css") }))

            browser.closeTab(tab)
            site.release()

            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(!site.wasAsked("/late.js"))
            #expect(tab.rootFrame.js.evaluate("typeof window.ran") == "undefined")
        }
    }

    @Test func aClosedTabDoesNotWaitForItsServer() async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            let browser: Browser = try #require(tab.browser)
            browser.newTab(site.address("/slow"))
            weak var closed: BrowserTab? = browser.activeTab
            weak var frame: Frame? = closed?.rootFrame
            try #require(closed !== tab)
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow") }))

            browser.closeTab(try #require(closed))

            #expect(await Self.pump({ closed == nil && frame == nil }))
        }
    }

    @Test func aClosedTabDoesNotWaitForABackgroundImage() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .held)
        defer { server.stop() }
        let address: String = try await server.start()
        let pages: [String: String] = ["/": "<p>home</p>", "/pictured": "<p style=\"background-image: url(\(address))\">pictured</p>"]
        try await SlowSite.open(pages) { tab, site in
            let browser: Browser = try #require(tab.browser)
            browser.newTab(site.address("/pictured"))
            browser.pauseAnimationTimer()
            weak var closed: BrowserTab? = browser.activeTab
            weak var frame: Frame? = closed?.rootFrame
            try #require(closed !== tab)
            try #require(await ScriptedSite.wait({
                browser.advanceFrame()
                return server.requests.count == 1
            }))

            browser.closeTab(try #require(closed))

            #expect(await Self.pump({ closed == nil && frame == nil }))
        }
    }

    @Test func anIframeOnItsWayRunsNoScripts() async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            let browser: Browser = try #require(tab.browser)
            tab.load(site.address("/framed"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow") }))
            let child: Frame = try #require(tab.allFrames.first(where: { $0 !== tab.rootFrame }))

            browser.closeTab(tab)
            site.release()

            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(!site.wasAsked("/late.css"))
            #expect(child.url.scheme == "about")
            #expect(child.js == nil)
        }
    }

    // MARK: - What the page notices

    @Test func aTabCanBeClosedWithThePointerOverALink() async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            let browser: Browser = try #require(tab.browser)
            browser.newTab(site.address("/"))
            browser.pauseAnimationTimer()
            browser.selectTab(tab)
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var log = []; document.getElementById('link').addEventListener('mouseover', function () { log.push('over'); });")
            try #require(await ScriptedSite.wait({
                tab.move(MouseInput(position: Point(x: 40, y: 40)))
                browser.advanceFrame()
                return js.evaluate("log[0]") == "over"
            }))

            browser.closeTab(tab)

            #expect(browser.activeTab !== tab)
            #expect(browser.tabs.count == 1)
        }
    }

    // HTML §7.5.9 "unload a document": the page hears that it is hidden, and may still save its work.
    @Test(arguments: [false, true])
    func aPageHearsThatItsTabIsClosed(isLastTab: Bool) async throws {
        try await SlowSite.open(Self.pages) { tab, site in
            let browser: Browser = try #require(tab.browser)
            if !isLastTab {
                browser.newTab(site.address("/"))
                browser.pauseAnimationTimer()
                browser.selectTab(tab)
            }
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var seen = []; document.addEventListener('visibilitychange', function () { sessionStorage.setItem('state', document.visibilityState); seen.push(sessionStorage.getItem('state')); });")

            browser.closeTab(tab)

            #expect(js.evaluate("seen.join()") == "hidden")
            #expect(!js.isAttached)
        }
    }

    // MARK: - Helpers

    private static let pages: [String: String] = [
        "/": "<a id=link href=/next style='display: block; height: 100px'>home</a>",
        "/slow": "<link rel=stylesheet href=/late.css><script>window.ran = 1</script><script src=/late.js></script><p>slow</p>",
        "/styled": "<link rel=stylesheet href=/slow.css><script>window.ran = 1</script><script src=/late.js></script><p>styled</p>",
        "/framed": "<iframe src=/slow></iframe>",
        "/slow.css": "p { color: red }", "/late.css": "p { color: red }", "/late.js": "window.ran = 2",
    ]

    private static func browser(tabCount: Int) -> Browser {
        let browser: Browser = Browser()
        browser.usesAsyncLayout = false
        browser.resize(to: Size(width: 800, height: 600))
        for _ in 0..<tabCount {
            browser.newTab(WebURL("about:blank"))
        }
        browser.pauseAnimationTimer()
        return browser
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
