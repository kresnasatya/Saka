import Testing

@testable import Engine
@testable import TestSupport

@Suite
@MainActor
struct FocusNavigationTests {
    @Test func tabOrderUsesExplicitTabIndex() {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"""
                <button id="second" tabindex="2">second</button>
                <button id="first" tabindex="1">first</button>
                """#,
            rules: """
                html { width: 600px; }
                body { display: block; }
                button { display: inline; }
                """
        )

        #expect(page.tab.content.advanceTab())
        #expect(page.tab.focus?.attributes["id"] == "first")
        #expect(page.tab.content.advanceTab())
        #expect(page.tab.focus?.attributes["id"] == "second")
    }

    // CSS Containment 2 §4: skipped contents are neither focusable nor in the tab order.
    @Test func skippedContentsTakeNoFocus() {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<button id=a>a</button><div id=box tabindex=0 style='display: block; content-visibility: hidden'><p><button id=b>b</button></p></div><button id=c style='content-visibility: hidden'>c</button>", rules: ""
        )
        let order: [String?] = (0..<3).map { _ in
            page.tab.content.advanceTab()
            return page.tab.focus?.attributes["id"]
        }
        #expect(order == ["a", "box", "c"])
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        #expect(page.frame.js.evaluate("document.getElementById('a').focus(); document.getElementById('b').focus(); document.activeElement.id") == "a")
        #expect(page.frame.js.evaluate("var box = document.getElementById('box'); box.style.contentVisibility = 'visible'; getComputedStyle(box).width; document.getElementById('b').focus(); document.activeElement.id") == "b")
    }

    @Test func positiveTabIndexComesBeforeDocumentOrder() {
        let page: LayoutTestPage = Self.page(
            html: """
                <button id="plain">plain</button>
                <button id="zero" tabindex="0">zero</button>
                <button id="late" tabindex="2">late</button>
                <button id="early" tabindex="1">early</button>
                <button id="skipped" tabindex="-1">skipped</button>
            """
        )

        let order: [String?] = (0..<4).map { _ in
            page.tab.content.advanceTab()
            return page.tab.focus?.attributes["id"]
        }
        #expect(order == ["early", "late", "plain", "zero"])
        #expect(!page.tab.content.advanceTab())
    }

    @Test func equalPositiveTabIndexKeepsDocumentOrder() {
        let page: LayoutTestPage = Self.page(
            html: """
                <button id="a" tabindex="1">a</button>
                <button id="b" tabindex="1">b</button>
            """
        )

        #expect(page.tab.content.advanceTab())
        #expect(page.tab.focus?.attributes["id"] == "a")
        #expect(page.tab.content.advanceTab())
        #expect(page.tab.focus?.attributes["id"] == "b")
    }

    private static func page(html: String) -> LayoutTestPage {
        return LayoutTestPage(
            html: html,
            rules: """
                html { width: 600px; }
                body { display: block; }
                button { display: inline; }
            """
        )
    }
}
