import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct InsertAdjacentHTMLTests {
    private static let html: String = "<html><head></head><body><div id=box><p id=p><b id=b>x</b></p></div></body></html>"

    @Test(arguments: [
        ("beforebegin", "<i>1</i>2<p id=\"p\"><b id=\"b\">x</b></p>"), ("afterbegin", "<p id=\"p\"><i>1</i>2<b id=\"b\">x</b></p>"),
        ("beforeend", "<p id=\"p\"><b id=\"b\">x</b><i>1</i>2</p>"), ("AfterEnd", "<p id=\"p\"><b id=\"b\">x</b></p><i>1</i>2"),
    ])
    func theMarkupGoesToItsPlace(position: String, expected: String) {
        #expect(evaluate("var b = $('b'); $('p').insertAdjacentHTML('\(position)', '<i>1</i>2') === undefined && b === $('b') ? $('box').innerHTML : 'moved'") == expected)
    }

    @Test(arguments: [
        ("$('p').insertAdjacentHTML('middle', 'x')", "SyntaxError"), ("$('p').insertAdjacentHTML('beforeend')", "TypeError"),
        ("document.createElement('p').insertAdjacentHTML('beforebegin', 'x')", "NoModificationAllowedError"), ("document.createElement('p').insertAdjacentHTML('afterend', 'x')", "NoModificationAllowedError"),
        ("document.documentElement.insertAdjacentHTML('afterend', 'x')", "NoModificationAllowedError"), ("document.createElement('p').insertAdjacentHTML('beforeend', 'x')", "none"),
    ])
    func wrongPlacesThrow(code: String, expected: String) {
        #expect(evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == expected)
    }

    @Test func scriptsInTheMarkupDoNotRun() {
        #expect(evaluate("window.ran = 0; $('p').insertAdjacentHTML('beforeend', '<script>ran++<\\/script>'); [ran, $('p').lastChild.tagName].join()") == "0,SCRIPT")
    }

    @Test func insideAScriptMarkupIsText() {
        #expect(evaluate("var s = document.createElement('script'); s.insertAdjacentHTML('beforeend', '<b>1</b>'); s.childNodes.length + s.text") == "1<b>1</b>")
    }

    @Test func emptyMarkupChangesNothing() {
        #expect(evaluate("$('p').insertAdjacentHTML('beforeend', ''); $('p').innerHTML") == "<b id=\"b\">x</b>")
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return withExtendedLifetime(page, {
            page.frame.js.run(script: "setUp", code: "function $(id) { return document.getElementById(id); }")
            return page.frame.js.evaluate(code)
        })
    }
}
