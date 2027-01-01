import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TabServicesTests {
    private func makeTab(in browser: Browser) throws -> BrowserTab {
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        return try #require(browser.activeTab)
    }

    @Test func aTabKeepsTheServicesItWasMadeWith() throws {
        let browser: Browser = Browser()
        defer { browser.stopAnimationTimer() }
        browser.services.showConfirm = { (_: String, _: String) -> Bool in true }
        let tab: BrowserTab = try makeTab(in: browser)

        browser.services.showConfirm = { (_: String, _: String) -> Bool in false }

        #expect(tab.confirmsResubmit())
        #expect(try !makeTab(in: browser).confirmsResubmit())
    }

    @Test func tabsOfTwoBrowsersAnswerWithTheirOwnServices() throws {
        let agreeing: Browser = Browser()
        let refusing: Browser = Browser()
        defer {
            agreeing.stopAnimationTimer()
            refusing.stopAnimationTimer()
        }
        agreeing.services.showConfirm = { (_: String, _: String) -> Bool in true }
        refusing.services.showConfirm = { (_: String, _: String) -> Bool in false }

        let first: BrowserTab = try makeTab(in: agreeing)
        let second: BrowserTab = try makeTab(in: refusing)

        #expect(first.confirmsResubmit())
        #expect(!second.confirmsResubmit())
    }

    @Test func aPageSourceOfOneBrowserIsNotUsedByTheTabsOfAnother() async throws {
        let answering: Browser = Browser()
        let plain: Browser = Browser()
        defer {
            answering.stopAnimationTimer()
            plain.stopAnimationTimer()
        }
        answering.services.pageSource = { (_: WebURL) -> (status: Int, headers: [String: String], content: String)? in (200, [:], "x") }

        let first: BrowserTab = try makeTab(in: answering)
        let second: BrowserTab = try makeTab(in: plain)

        #expect(first.services.pageSource != nil)
        #expect(second.services.pageSource == nil)
    }
}
