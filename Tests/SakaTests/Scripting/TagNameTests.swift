import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TagNameTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p><svg><path></path><foreignObject><b>y</b></foreignObject></svg>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    // DOM §4.9 "HTML-uppercased qualified name"
    @Test(arguments: [
        ("document.querySelector('p')", "P"), ("document.createElement('dIv')", "DIV"), ("document.documentElement", "HTML"),
        ("document.querySelector('svg')", "svg"), ("document.querySelector('path')", "path"), ("document.querySelector('b')", "B"),
        ("document.querySelector('p').firstChild", "undefined"),
    ])
    func htmlNamesAreInCapitalsAndOthersAreNot(code: String, expected: String) {
        #expect(Self.js.evaluate("String(\(code).tagName)") == expected)
    }
}
