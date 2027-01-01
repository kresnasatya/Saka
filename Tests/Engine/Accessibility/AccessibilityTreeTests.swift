import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AccessibilityTreeTests {
    private static let html: String = #"<p>first</p><button id="b" aria-label="press me">x</button><div aria-live="polite">news</div>"#
    private static let rules: String = "p, div, button { display: block; margin: 0; height: 40px; }"

    private func tree() -> AccessibilityTree {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: Self.rules)
        let root: AccessibilityNode = AccessibilityNode(node: page.frame.nodes)
        root.build()
        return AccessibilityTree(root, focus: nil, documents: [page.frame.dom.id])
    }

    @Test func theValuesHoldTheTextOfTheTreeInOrder() {
        let values: AccessibilityTree = tree()
        let texts: [String] = values.entries.map(\.text).filter({ !$0.isEmpty })
        #expect(texts.first == "first" && texts.contains("press me") && texts.last == "news")
    }

    @Test func theRoleAndTheLiveRegionAreKept() {
        let values: AccessibilityTree = tree()
        #expect(values.entries.first(where: { $0.text == "press me" })?.role == "button")
        #expect(values.entries.first(where: { $0.live == "polite" })?.announcement == "news")
    }

    @Test func aPointInABoxHitsTheEntryOfThatBox() throws {
        let values: AccessibilityTree = tree()
        let button: AccessibilityEntry = try #require(values.entries.first(where: { $0.role == "button" }))
        let hit: AccessibilityEntry? = values.hitTest(x: button.bounds.left + 1, y: button.bounds.top + 1)
        #expect(hit?.key == button.key)
        #expect(values.hitTest(x: -50, y: -50) == nil)
    }

    @Test func theTreeCanLeaveItsThread() {
        let values: AccessibilityTree = tree()
        let sendable: any Sendable = values
        #expect(sendable is AccessibilityTree)
    }

    @Test func theWindowGetsTheTreeOfItsActiveTabAsAnUpdate() async throws {
        let browser: Browser = Browser()
        defer { browser.stopAnimationTimer() }
        browser.accessibilityIsOn = true
        browser.newTab(WebURL("about:blank"))
        browser.pauseAnimationTimer()
        let tab: BrowserTab = try #require(browser.activeTab)
        tab.content.rootFrame.replaceDOM(HTMLParser(body: "<button>go</button>").parse())

        tab.needAccessibility()
        tab.runAnimationFrame()

        #expect(tab.accessibility != nil)
    }
}
