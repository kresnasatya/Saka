import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ElementsByNameTests {
    // HTML §3.1.7 "getElementsByName()"
    @Test(arguments: [
        ("var l = document.getElementsByName('a'); [l.length, l[0].id, l[1].id, l instanceof NodeList]", "2,one,two,true"), ("document.getElementsByName('A').length", "0"), ("document.getElementsByName('q\"]').length", "1"),
        ("var l = document.getElementsByName('a'), was = l.length; one.setAttribute('name', 'b'); var then = l.length; one.name = 'a'; one.remove(); [was, then, l.length]", "2,1,1"),
        ("var s = document.createElementNS('http://www.w3.org/2000/svg', 'g'); s.setAttribute('name', 'a'); document.body.appendChild(s); document.getElementsByName('a').length", "2"),
        ("var name; try { document.getElementsByName(); } catch (e) { name = e.name; } name", "TypeError"),
    ])
    func elementsAreFoundByTheirName(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<body><input id=\"one\" name=\"a\"><p id=\"two\" name=\"a\"></p><p name='q\"]'></p></body>", rules: "")
        withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.engine.setGlobal("__code", .string(code))
            #expect(js.evaluate("var one = document.getElementById('one'); String((0, eval)(__code))") == expected)
        })
    }
}
