import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct BrowserChangeNoticeTests {
    private func makeBrowser() -> Browser {
        let browser: Browser = Browser(tracePath: NSTemporaryDirectory() + "notice-\(UUID().uuidString).trace")
        browser.usesAsyncLayout = false
        browser.resize(to: Size(width: 400, height: 300))
        return browser
    }

    @Test func openingATabIsAnnouncedBeforeItHappens() {
        let browser: Browser = makeBrowser()
        defer { browser.stopAnimationTimer() }
        var tabCounts: [Int] = []
        var hadActiveTab: [Bool] = []
        browser.onWillChange = { [unowned browser] in
            tabCounts.append(browser.tabs.count)
            hadActiveTab.append(browser.activeTab != nil)
        }

        browser.newTab(WebURL("about:blank"))

        #expect(browser.tabs.count == 1)
        #expect(tabCounts.contains(0))
        #expect(!tabCounts.contains(1))
        #expect(hadActiveTab.first == false)
    }

    @Test func selectingAndClosingTabsIsAnnounced() throws {
        let browser: Browser = makeBrowser()
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("about:blank"))
        browser.newTab(WebURL("about:blank"))
        let first: BrowserTab = browser.tabs[0]
        let second: BrowserTab = browser.tabs[1]
        var activeTabs: [ObjectIdentifier?] = []
        var tabCounts: [Int] = []
        browser.onWillChange = { [unowned browser] in
            activeTabs.append(browser.activeTab.map({ ObjectIdentifier($0) }))
            tabCounts.append(browser.tabs.count)
        }

        browser.selectTab(first)
        #expect(activeTabs.contains(ObjectIdentifier(second)))

        activeTabs.removeAll()
        browser.closeTab(first)
        #expect(tabCounts.contains(2))
        #expect(activeTabs.contains(ObjectIdentifier(first)))
        #expect(browser.activeTab === second)
    }

    @Test func aColorModeIsAnnouncedWhenAskedForAndShownLater() async {
        let browser: Browser = makeBrowser()
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        var asked: [Bool] = []
        browser.onWillChange = { [unowned browser] in asked.append(browser.prefersDark) }

        browser.togglePrefersDark()
        #expect(browser.prefersDark)
        #expect(asked == [false])

        #expect(await ScriptedSite.wait({
            if browser.commitedPrefersDark { return true }
            browser.advanceFrame()
            return false
        }))
    }

    @Test func aShownColorModeIsAnnouncedBeforeItChanges() async throws {
        let browser: Browser = makeBrowser()
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        let tab: BrowserTab = try #require(browser.activeTab)
        try #require(await browser.settle(until: { tab.isLoaded }))
        var shown: [Bool] = []
        browser.onWillChange = { [unowned browser] in shown.append(browser.commitedPrefersDark) }

        browser.frameLane.commit(
            FrameSnapshot(
                scroll: ScrollState(scroll: 0, interestTop: 0, interestBottom: 1000, maxScroll: 0),
                display: DisplaySnapshot(ops: [], updates: nil, revision: 99, canvasBackground: nil),
                preferences: ColorPreferences(prefersDark: true, usesForcedColors: false),
                layout: PaintedLayout(size: Size(width: 400, height: 300), time: 0)
            ),
            of: tab.laneID
        )

        #expect(await ScriptedSite.wait({ browser.commitedPrefersDark }))
        #expect(shown.first == false)
    }

    @Test func loadedTitleIsAnnounced() async throws {
        let path: String = NSTemporaryDirectory() + "notice-\(UUID().uuidString).html"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try "<title>Hello</title><p>x</p>".write(toFile: path, atomically: true, encoding: .utf8)
        let browser: Browser = makeBrowser()
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("file://" + path))
        browser.pauseAnimationTimer()
        let tab: BrowserTab = try #require(browser.activeTab)
        #expect(await ScriptedSite.wait({ tab.title == "Hello" }))
        var notices: Int = 0
        browser.onWillChange = { notices += 1 }

        #expect(await ScriptedSite.wait({
            browser.advanceFrame()
            return notices > 0
        }))
    }

    @Test func aTitleSetByAScriptIsAnnouncedBeforeItChanges() throws {
        let browser: Browser = makeBrowser()
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        let tab: BrowserTab = try #require(browser.activeTab)
        tab.rootFrame.replaceDOM(HTMLParser(body: "<title>old</title>").parse())
        tab.rootFrame.setJSRuntime(JSRuntime(frame: tab.rootFrame))
        tab.rootFrame.js.run(script: "test", code: "document.title = 'first'")
        var titles: [String] = []
        browser.onWillChange = { titles.append(tab.title) }

        tab.rootFrame.js.run(script: "test", code: "document.title = 'second'")

        #expect(titles == ["first"])
        #expect(tab.title == "second")
    }
}
