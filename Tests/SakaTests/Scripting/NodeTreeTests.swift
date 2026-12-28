import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NodeTreeTests {
    private static let html: String = "<html><body><div id=a class=box>one<p id=b class='c d'><i id=i>x</i></p>two</div><p id=last>z</p></body></html>"

    // MARK: - Relations

    @Test(arguments: [
        ("[a.contains(i), a.contains(a), i.contains(a), a.contains(null), a.contains(last), document.contains(i), a.contains(a.firstChild)]", "true,true,false,false,false,true,true"),
        ("[document.contains(document), document.contains(new Text()), a.contains(document)]", "true,false,false"),
        ("[a.lastChild.data, a.lastElementChild.id, a.childElementCount, a.hasChildNodes(), i.firstChild.hasChildNodes(), new Text().lastChild]", "two,b,1,true,false,"),
        ("[b.nextElementSibling, a.nextElementSibling.id, last.previousElementSibling.id, a.firstChild.nextElementSibling.id, a.previousElementSibling]", ",last,a,b,"),
        ("[a.ownerDocument === document, document.ownerDocument, new Text().ownerDocument === document]", "true,,true"),
        ("[a.compareDocumentPosition(i), i.compareDocumentPosition(a), a.compareDocumentPosition(last), last.compareDocumentPosition(a), a.compareDocumentPosition(a), a.compareDocumentPosition(document)]", "20,10,4,2,0,10"),
        ("var loose = document.createElement('p'), way = a.compareDocumentPosition(loose); [way & 1, way === a.compareDocumentPosition(loose), (way & 6) !== (loose.compareDocumentPosition(a) & 6)]", "1,true,true"),
        ("[i.closest('.box').id, i.closest('i').id, i.closest('.none'), i.matches('p i'), i.matches('p'), b.matches('.c.d')]", "a,i,,true,false,true"),
    ])
    func nodesKnowTheirPlace(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test func aShadowTreeIsAnotherTree() {
        #expect(evaluate("var r = a.attachShadow({ mode: 'open' }), s = r.appendChild(document.createElement('b')); [a.contains(s), r.contains(s), document.contains(s), s.closest('div'), s.ownerDocument === document, a.compareDocumentPosition(s) & 1]")
            == "false,true,false,,true,1")
    }

    // MARK: - Copies

    @Test(arguments: [
        ("var c = b.cloneNode(true); [c === b, c.id, c.className, c.innerHTML, c.parentNode, c.isConnected, b.parentNode === a]", #"false,b,c d,<i id="i">x</i>,,false,true"#), ("[b.cloneNode().childNodes.length, b.cloneNode(false).id]", "0,b"),
        ("[a.firstChild.cloneNode().data, document.importNode(i, true).textContent]", "one,x"), ("var f = document.createDocumentFragment(); f.append('x', i); var c = f.cloneNode(true); [c.childNodes.length, f.childNodes.length, c.nodeType]", "2,2,11"),
        ("var h = document.createElement('div'); h.attachShadow({ mode: 'open' }); [h.cloneNode(true).shadowRoot]", ""), ("try { a.attachShadow({ mode: 'open' }).cloneNode(); } catch (error) { [error.name] }", "NotSupportedError"),
    ])
    func aCopyIsANodeOfItsOwn(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    // MARK: - Points and focus

    @Test func aPointNamesTheElementThere() {
        #expect(evaluate("""
            var r = i.getBoundingClientRect(), x = r.left + 1, y = r.top + 1, seen = [document.elementFromPoint(x, y).id, document.elementFromPoint(-1, 5), document.elementFromPoint(9999, 5)];
            var root = a.attachShadow({ mode: 'open' }); root.innerHTML = '<b id=deep style="display: block; height: 50px">deep</b>'; r = root.firstChild.getBoundingClientRect();
            seen.concat(document.elementFromPoint(r.left + 1, r.top + 1).id, root.elementFromPoint(r.left + 1, r.top + 1).id)
        """) == "i,,,a,deep")
    }

    @Test func theDocumentKnowsWhatHasFocus() {
        #expect(evaluate("""
            var seen = [document.activeElement === document.body], input = document.createElement('input'), inside = document.createElement('input'), root = a.attachShadow({ mode: 'open' }); input.id = 'field'; inside.id = 'inside';
            document.body.append(input); root.append(inside); input.focus(); seen.push(document.activeElement.id, root.activeElement); inside.focus(); seen.push(document.activeElement.id, root.activeElement.id); seen
        """) == "true,field,,a,inside")
    }

    // MARK: - Fields

    @Test(arguments: [
        ("var f = document.createElement('input'); var seen = [f.type, f.name, f.value]; f.type = 'HIDDEN'; f.name = 'token'; f.value = 'abc'; seen.concat(f.type, f.getAttribute('type'), f.name, f.value)", "text,,,hidden,HIDDEN,token,abc"),
        ("var f = document.createElement('input'); f.type = 'nonsense'; [f.type, f.getAttribute('type')]", "text,nonsense"),
    ])
    func aFieldTellsItsKind(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test func aHiddenFieldTakesNoPlace() throws {
        let page: LayoutTestPage = Self.page()
        page.frame.js.run(script: "test", code: "var f = document.createElement('input'); a.append(f); f.type = 'hidden';")
        page.frame.render()
        #expect(page.frame.js.evaluate("f.getBoundingClientRect().width") == 0)
        expectIncrementalMatchesFull(page)
    }

    private static func page() -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "body, div, p { display: block; }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "var a = document.getElementById('a'), b = document.getElementById('b'), i = document.getElementById('i'), last = document.getElementById('last');")
        return page
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = Self.page()
        return withExtendedLifetime(page, { page.frame.js.evaluate("(0, eval)(`\(code)`).join()") })
    }
}
