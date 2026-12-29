import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LocalNameTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p><svg><path></path></svg>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    // DOM §4.9
    @Test(arguments: [
        ("document.querySelector('p')", "p"), ("document.createElement('dIv')", "div"), ("document.documentElement", "html"), ("document.querySelector('path')", "path"),
        ("document.createElementNS('http://www.w3.org/2000/svg', 's:rect')", "rect"), ("document.implementation.createHTMLDocument('').body", "body"),
        ("document.querySelector('p').firstChild", "undefined"), ("document", "undefined"),
    ])
    func anElementTellsItsNameAsItIs(code: String, expected: String) {
        #expect(Self.js.evaluate("String((\(code)).localName)") == expected)
    }

    @Test func theNameCannotBeChanged() {
        #expect(Self.js.evaluate("var p = document.createElement('p'); p.localName = 'x'; p.localName") == "p")
    }
}
