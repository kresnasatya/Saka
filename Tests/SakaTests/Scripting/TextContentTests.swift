import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TextContentTests {
    // DOM §4.4 "textContent" and §4.10 "data"
    @Test(arguments: [
        ("t.textContent = 'two'; [p.innerHTML, t.data, p.firstChild === t]", "two<!--c-->,two,true"), ("c.textContent = 'd'; p.innerHTML", "one<!--d-->"), ("t.textContent = null; [t.data === '', p.childNodes.length]", "true,2"),
        ("t.textContent = 5; p.textContent", "5"), ("t.data = null; t.data === ''", "true"), ("t.data = undefined; t.data", "undefined"), ("p.textContent = null; [p.childNodes.length, p.textContent === '']", "0,true"),
        ("p.textContent = undefined; p.childNodes.length", "0"), ("p.textContent = 'x'; [p.innerHTML, t.parentNode]", "x,"),
    ])
    func textCanBeSetOnEveryKindOfNode(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"p\">one<!--c--></p>", rules: "")
        withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.engine.setGlobal("__code", .string(code))
            #expect(js.evaluate("var p = document.getElementById('p'), t = p.firstChild, c = p.childNodes[1]; String((0, eval)(__code))") == expected)
        })
    }
}
