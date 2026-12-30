import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct InnerTextTests {
    // MARK: - Writing

    @Test(arguments: [
        ("d.innerText = 'a<b'; d.innerHTML", "a&lt;b"), ("d.innerText = 'one\\\\ntwo\\\\r\\\\n\\\\rthree'; d.innerHTML", "one<br>two<br><br>three"),
        ("d.innerText = ''; String(d.childNodes.length)", "0"), ("d.innerText = null; d.innerHTML", ""), ("d.innerText = '\\\\n'; d.innerHTML", "<br>"),
        ("var s = document.createElement('style'); s.innerText = 'p { color: red }'; s.textContent", "p { color: red }"),
    ])
    func textCanBeWritten(code: String, expected: String) {
        #expect(Self.evaluate(code) == expected)
    }

    @Test func aStyleWrittenThisWayCounts() {
        let page: LayoutTestPage = Self.page()
        page.frame.js.run(script: "test", code: """
            var root = d.attachShadow({ mode: 'closed' }), s = document.createElement('style'), p = document.createElement('p');
            s.innerText = 'p { width: 77px; }'; root.appendChild(s); root.appendChild(p);
        """)
        #expect(page.frame.js.evaluate("getComputedStyle(p).width") == "77px")
        withExtendedLifetime(page, {})
    }

    // MARK: - Reading

    @Test(arguments: [
        ("  a \\\\n b  <b>c</b> ", "a b c"), ("one<br>two", "one\ntwo"), ("<div>a</div><div>b</div>c", "a\nb\nc"), ("<p>a</p><p>b</p>", "a\n\nb"),
        ("a<span style='display:none'>x</span>b", "ab"), ("a<span style='visibility:hidden'>x</span>b", "ab"), ("<pre>a  b\\\\n c</pre>", "a  b\n c"),
        ("a<div style='content-visibility:hidden'>x<b>y</b></div>b", "a\nb"), ("a<b style='content-visibility:hidden'>x</b>b", "axb"),
        ("<script>var x;<\\/script><style>p{}</style>y", "y"), ("<div><div>a</div></div><div></div>b", "a\nb"),
    ])
    func onlyShownTextIsRead(html: String, expected: String) {
        #expect(Self.evaluate("d.innerHTML = \"\(html)\"; d.innerText") == expected)
    }

    // CSS Containment 2 §4.5
    @Test func skippedContentsHaveNoText() {
        #expect(Self.evaluate("d.innerHTML = '<div style=\\\"content-visibility:hidden\\\"><p>x</p></div>'; d.firstChild.innerText + '|' + d.firstChild.firstChild.innerText + '|' + d.textContent") == "||x")
    }

    @Test func aHiddenElementGivesAllItsText() {
        #expect(Self.evaluate("d.innerHTML = ' a <i>b</i>'; d.style.display = 'none'; d.innerText") == " a b")
        #expect(Self.evaluate("var loose = document.createElement('div'); loose.innerHTML = ' a <i>b</i>'; loose.innerText") == " a b")
    }

    // MARK: - Helpers

    private static func page() -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><div id=t>x</div></body></html>", rules: "")
        page.frame.setStyleRules(CSSParser("html, body, div, p, pre { display: block; } pre { white-space: pre; } script, style, head { display: none; }", origin: .userAgent).parse().rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "var d = document.getElementById('t')")
        return page
    }

    private static func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = page()
        return withExtendedLifetime(page, { page.frame.js.evaluate("(0, eval)(`\(code)`)") })
    }
}
