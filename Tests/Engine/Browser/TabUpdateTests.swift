import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TabUpdateTests {
    private func envelope(_ tab: BrowserTab, _ sequence: UInt64, _ update: TabUpdate) -> TabUpdateEnvelope {
        return TabUpdateEnvelope(tab: tab.tabID, sequence: sequence, update: update)
    }

    @Test func anUpdateOlderThanOneAlreadyShownIsDropped() {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        tab.receive(envelope(tab, 1_000, .cursor(.pointer)))
        tab.receive(envelope(tab, 999, .cursor(.text)))
        #expect(tab.cursor == .pointer)
    }

    @Test func updatesOfAClosedTabNeverReachTheWindow() {
        let browser: Browser = Browser()
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        let tab: BrowserTab = browser.tabs[0]
        var notices: Int = 0
        browser.closeTab(tab)
        browser.onWillChange = { notices += 1 }

        tab.receive(envelope(tab, 1_000_000, .cursor(.pointer)))
        browser.tabUpdated(envelope(tab, 1_000_001, .cursor(.text)), of: tab)

        #expect(notices == 0)
        #expect(tab.cursor != .text)
    }

    @Test func theWindowHearsOfAnUpdateBeforeItIsShown() {
        let browser: Browser = Browser()
        defer { browser.stopAnimationTimer() }
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        let tab: BrowserTab = browser.tabs[0]
        var shownWhenTold: [CursorKind] = []
        browser.onWillChange = { shownWhenTold.append(tab.cursor) }

        browser.tabUpdated(envelope(tab, 1_000_000, .cursor(.pointer)), of: tab)

        #expect(shownWhenTold.first == .auto)
        #expect(tab.cursor == .pointer)
    }

    @Test func aKeyTheTabDidNotUseRunsTheWaitingAction() {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        var ran: [String] = []
        tab.pressKey(KeyInput(key: "Tab", code: "Tab"), unused: { ran.append("unused") })
        #expect(ran == ["unused"])
    }

    @Test func updatesCarryIncreasingSequences() {
        let sequence: TabSequence = TabSequence()
        let numbers: [UInt64] = (0..<5).map({ _ in sequence.next() })
        #expect(numbers == numbers.sorted() && Set(numbers).count == 5)
    }
}
