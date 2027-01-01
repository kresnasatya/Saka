import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TabSettingsTests {
    private func open(_ count: Int = 1) -> Browser {
        let browser: Browser = Browser()
        for _ in 0..<count { browser.newTab(WebURL("about:blank")) }
        browser.pauseAnimationTimer()
        return browser
    }

    @Test func aTabIsOpenOnlyOnceTheBrowserGaveItSettings() {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        #expect(!tab.content.isOpen)
        let browser: Browser = open()
        #expect(browser.tabs[0].content.isOpen)
        browser.closeTab(browser.tabs[0])
    }

    @Test func onlyTheActiveTabKnowsItIsActive() {
        let browser: Browser = open(2)
        defer { browser.stopAnimationTimer() }
        let (first, second): (BrowserTab, BrowserTab) = (browser.tabs[0], browser.tabs[1])
        #expect(!first.content.isActive && second.content.isActive)

        browser.selectTab(first)

        #expect(first.content.isActive && !second.content.isActive)
    }

    @Test func aClosedTabHasNoSettingsAndNoPageVisibility() {
        let browser: Browser = open()
        defer { browser.stopAnimationTimer() }
        let tab: BrowserTab = browser.tabs[0]
        #expect(tab.content.isVisible)

        browser.closeTab(tab)

        #expect(!tab.content.isOpen)
        #expect(!tab.content.isVisible)
    }

    @Test func whatThePageAsksTheBrowserFollowsTheBrowser() {
        let browser: Browser = open()
        defer { browser.stopAnimationTimer() }
        let tab: BrowserTab = browser.tabs[0]

        browser.usesAsyncLayout = true
        browser.forceFullLayout = true
        browser.display = DisplayInfo(scale: 3)
        browser.hasSystemFocus = false
        browser.isWindowVisible = false

        #expect(tab.content.usesAsyncLayout)
        #expect(tab.content.forcesFullLayout)
        #expect(tab.content.rootFrame.devicePixelRatio == 3)
        #expect(!tab.content.isVisible)
        #expect(tab.content.settings?.hasFocus == false)
    }
}
