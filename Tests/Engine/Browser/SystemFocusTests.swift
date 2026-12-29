import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct SystemFocusTests {
    // HTML §6.6.4 "has focus steps"
    @Test func aPageHasTheFocusWhileItsWindowHasIt() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            let browser: Browser = try #require(tab.browser)
            #expect(js.evaluate("document.hasFocus()") == true)
            browser.hasSystemFocus = false
            #expect(js.evaluate("document.hasFocus()") == false)
            browser.hasSystemFocus = true
            #expect(js.evaluate("document.hasFocus()") == true)
        }
    }

    @Test func aTabInTheBackgroundHasNoFocus() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let browser: Browser = try #require(tab.browser)
            browser.newTab(tab.url)
            #expect(tab.rootFrame.js.evaluate("document.hasFocus()") == false)
            browser.selectTab(tab)
            #expect(tab.rootFrame.js.evaluate("document.hasFocus()") == true)
        }
    }

    @Test(arguments: IframePage.Child.allCases)
    func aFrameHasTheFocusOnlyWhenItIsInside(child: IframePage.Child) async throws {
        try await IframePage.open(child) { page in
            #expect(page.outer.evaluate("document.hasFocus()") == true)
            #expect(page.inner.evaluate("document.hasFocus()") == false)
            page.tab.setFocusedFrame(page.child)
            #expect(page.outer.evaluate("document.hasFocus()") == true)
            #expect(page.inner.evaluate("document.hasFocus()") == true)
        }
    }

    @Test func aDocumentThatIsNotShownHasNoFocus() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            #expect(tab.rootFrame.js.evaluate("document.implementation.createHTMLDocument('').hasFocus()") == false)
        }
    }
}
