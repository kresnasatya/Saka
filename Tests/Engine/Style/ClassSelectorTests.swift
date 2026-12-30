import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// Selectors 4 §6.6
@Suite(.serialized)
@MainActor
struct ClassSelectorTests {
    nonisolated private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    // Infra §4.6 "ASCII whitespace"
    nonisolated private static let separators: [String] = [" ", "\n", "\t", "\u{C}", "\r\n", "&#13;", " \n\t  "]

    @Test(arguments: separators)
    func anyWhitespaceSeparatesClasses(separator: String) {
        let page: LayoutTestPage = Self.page(separator, rules: ".two { background-color: red }")
        #expect(Self.isRed(page, "outer"))
        #expect(JSRuntime(frame: page.frame).evaluate("[document.querySelectorAll('.one.two').length, document.querySelectorAll('.three').length].join()") == "1,1")
    }

    @Test(arguments: separators)
    func anAncestorIsFoundByAnyOfItsClasses(separator: String) {
        let page: LayoutTestPage = Self.page(separator, rules: ".two .four { background-color: red }")
        #expect(Self.isRed(page, "inner"))
        #expect(!Self.isRed(page, "outer"))
    }

    @Test(arguments: separators)
    func aMediaQueryWithManyRulesFindsThem(separator: String) {
        let others: String = (0..<20).map({ ".k\($0) { color: blue }" }).joined()
        let page: LayoutTestPage = Self.page(separator, rules: "@media (min-width: 600px) { \(others) .two { background-color: red } }")
        #expect(Self.isRed(page, "outer"))
        page.frame.setViewport(width: 400, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        page.frame.render()
        #expect(!Self.isRed(page, "outer"))
    }

    @Test(arguments: separators)
    func aPressedAncestorRestylesThem(separator: String) throws {
        let page: LayoutTestPage = Self.page(separator, rules: "#outer:active .four { background-color: red }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        let press: MouseInput = MouseInput(position: page.textPoint("press", offset: 1))
        page.tab.press(press)
        page.frame.render()
        #expect(Self.isRed(page, "inner"))
        page.tab.release(press)
        page.frame.render()
        #expect(!Self.isRed(page, "inner"))
    }

    @Test(arguments: ["\u{A0}", "\u{B}", "\u{2003}", "-", ""])
    func nothingElseSeparatesThem(separator: String) {
        let page: LayoutTestPage = Self.page(separator, rules: ".one, .two { background-color: red }")
        #expect(!Self.isRed(page, "outer"))
    }

    private static func page(_ separator: String, rules: String) -> LayoutTestPage {
        return LayoutTestPage(html: "<div id=\"outer\" class=\"one\(separator)two\">press<p id=\"inner\" class=\"three\(separator)four\">x</p></div>", rules: "div, p { display: block } " + rules)
    }

    private static func isRed(_ page: LayoutTestPage, _ id: String) -> Bool {
        return page.firstElement(id: id)?.style.computed.visual.background.color == red
    }
}
