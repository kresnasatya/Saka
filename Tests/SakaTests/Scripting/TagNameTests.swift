import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct TagNameTests {
    // DOM §4.9 "HTML-uppercased qualified name"
    @Test(arguments: [
        ("document.querySelector('p')", "P"), ("document.createElement('dIv')", "DIV"), ("document.documentElement", "HTML"),
        ("document.querySelector('svg')", "svg"), ("document.querySelector('path')", "path"), ("document.querySelector('b')", "B"),
        ("document.querySelector('p').firstChild", "undefined"),
    ])
    func htmlNamesAreInCapitalsAndOthersAreNot(code: String, expected: String) {
        let html: String = "<p>x</p><svg><path></path><foreignObject><b>y</b></foreignObject></svg>"
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        #expect(js.evaluate("String(\(code).tagName)") == expected)
    }
}
