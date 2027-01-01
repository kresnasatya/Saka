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

    @Test func colorModesAreAnnouncedWhenAskedForAndWhenShown() async {
        let browser: Browser = makeBrowser()
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        var asked: [Bool] = []
        var shown: [Bool] = []
        browser.onWillChange = { [unowned browser] in
            asked.append(browser.prefersDark)
            shown.append(browser.commitedPrefersDark)
        }

        browser.togglePrefersDark()
        #expect(browser.prefersDark)
        #expect(asked == [false])

        let deadline: Date = Date().addingTimeInterval(10)
        while !browser.commitedPrefersDark, Date() < deadline {
            browser.advanceFrame()
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(browser.commitedPrefersDark)
        #expect(!shown.contains(true))
        #expect(shown.count >= 2)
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
        let deadline: Date = Date().addingTimeInterval(10)
        while tab.title != "Hello", Date() < deadline {
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(tab.title == "Hello")
        var notices: Int = 0
        browser.onWillChange = { notices += 1 }

        while notices == 0, Date() < deadline {
            browser.advanceFrame()
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(notices > 0)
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
