import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NodeListTests {
    private static let html: String = """
        <html><head></head><body><div id="box"><p id="a" class="x">1</p>text<p id="b" class="x">2</p></div>
        <form id="f"><input id="i" name="one"><input type="radio" name="r" value="v1"><input type="radio" name="r" checked><button name="go">x</button></form>
        </body></html>
        """

    // MARK: - Classes

    @Test(arguments: [
        ("document.querySelectorAll('p')", "NodeList"), ("box.querySelectorAll('p')", "NodeList"), ("box.childNodes", "NodeList"), ("document.childNodes", "NodeList"),
        ("box.children", "HTMLCollection"), ("document.children", "HTMLCollection"), ("document.getElementsByTagName('p')", "HTMLCollection"),
        ("box.getElementsByTagName('p')", "HTMLCollection"), ("document.forms", "HTMLCollection"), ("document.images", "HTMLCollection"),
        ("document.links", "HTMLCollection"), ("document.scripts", "HTMLCollection"), ("f.elements", "HTMLFormControlsCollection"),
        ("f.elements.namedItem('r')", "RadioNodeList"), ("box.attributes[0].childNodes", "NodeList"), ("document.createDocumentFragment().children", "HTMLCollection"),
    ])
    func eachListHasItsClass(code: String, name: String) {
        #expect(evaluate("var l = \(code); [l instanceof \(name), l.constructor === \(name), Array.isArray(l), Object.prototype.toString.call(l), typeof l.item].join()")
            == "true,true,false,[object \(name)],function")
    }

    @Test func theSpecialListsAreAlsoTheOrdinaryOnes() {
        #expect(evaluate("[f.elements instanceof HTMLCollection, f.elements.namedItem('r') instanceof NodeList].join()") == "true,true")
    }

    @Test(arguments: ["new NodeList()", "new HTMLCollection()", "new RadioNodeList()", "NodeList.prototype.length", "NodeList.prototype.item(0)", "box.children.item()", "box.children.namedItem()"])
    func wrongUsesThrow(code: String) {
        #expect(evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == "TypeError")
    }

    // MARK: - Items

    @Test(arguments: [
        ("var l = document.querySelectorAll('p'); [l.length, l.item(0).id, l.item(1).id, l.item(2), l[1].id, l[2], l[-1], l['01'], l.item(4294967296).id].map(String)", "2,a,b,null,b,undefined,undefined,undefined,a"),
        ("Array.from(box.childNodes).map(function (n) { return n.nodeType; })", "1,3,1"), ("[...box.children].map(function (n) { return n.id; })", "a,b"),
        ("var seen = []; box.children.length; document.querySelectorAll('p').forEach(function (n, i, l) { seen.push(n.id + i + l.length); }); seen", "a02,b12"),
        ("Array.from(box.childNodes.keys())", "0,1,2"), ("Array.from(document.querySelectorAll('p').entries()).map(function (e) { return e[0] + e[1].id; })", "0a,1b"),
        ("[NodeList.prototype.forEach === Array.prototype.forEach, NodeList.prototype[Symbol.iterator] === Array.prototype.values, 'forEach' in HTMLCollection.prototype]", "true,true,false"),
        ("Object.keys(document.querySelectorAll('p'))", "0,1"), ("[0 in box.children, 2 in box.children, 'item' in box.children, 'a' in box.children, 'z' in box.children]", "true,false,true,true,false"),
        ("var k = []; for (var n in document.querySelectorAll('p')) k.push(n); k.slice(0, 2)", "0,1"),
        ("Array.prototype.slice.call(box.children, 1).map(function (n) { return n.id; })", "b"),
    ])
    func itemsAreReadByPlace(code: String, expected: String) {
        #expect(evaluate("(function () { \(statement(code)) })().join()") == expected)
    }

    @Test(arguments: [
        ("[box.children.a === box.children[0], box.children.namedItem('b').id, box.children.namedItem(''), box.children.namedItem('z'), box.children.z].map(String)", "true,b,null,null,undefined"),
        ("[document.forms.f === f, f.elements.one.id, f.elements.go.tagName, f.elements.r.length]", "true,i,BUTTON,2"),
        ("Object.getOwnPropertyNames(f.elements)", "0,1,2,3,i,one,r,go"), ("[Object.keys(box.children), box.childNodes.a].map(String)", "0,1,undefined"),
        ("var d = Object.getOwnPropertyDescriptor(box.children, 'a'); [d.enumerable, d.writable, d.configurable, box.children.length.constructor === Number]", "false,false,true,true"),
        ("box.children[0].id = 'length'; [box.children.length, box.children.namedItem('length').id]", "2,length"),
    ])
    func aCollectionAlsoKnowsNames(code: String, expected: String) {
        #expect(evaluate("(function () { \(statement(code)) })().join()") == expected)
    }

    @Test func aRadioListKnowsTheCheckedValue() {
        #expect(evaluate("var r = f.elements.r, was = r.value; r.value = 'v1'; var now = r.value; r.value = 'none'; [was, now, r.value, r[0].checked, r[1].checked].join()") == "on,v1,v1,true,false")
        #expect(evaluate("var r = f.elements.r; r.value = 'on'; [r.value, r[0].checked, r[1].checked].join()") == "on,false,true")
    }

    @Test(arguments: [
        ("l[0] = 5", "TypeError"), ("l[9] = 5", "TypeError"), ("delete l[0]", "TypeError"), ("l.length = 5", "TypeError"), ("Object.freeze(l)", "TypeError"),
        ("l.mine = 5; if (l.mine !== 5) throw 0; delete l.mine; if ('mine' in l) throw 0", "none"), ("delete l[9]", "none"),
    ])
    func aScriptCannotChangeTheItems(code: String, expected: String) {
        for list: String in ["document.querySelectorAll('p')", "box.children"] {
            #expect(evaluate("(function () { 'use strict'; var l = \(list); try { \(code); } catch (error) { return error.name; } return 'none'; })()") == expected)
            #expect(evaluate("var l = \(list); l[0] = 5; l[0].id") == "a")
        }
    }

    // MARK: - Live and static

    @Test func onlyQuerySelectorAllGivesASnapshot() {
        #expect(evaluate("""
            var lists = [document.querySelectorAll('p'), box.childNodes, box.children, document.getElementsByTagName('p'), box.getElementsByTagName('p')];
            function sizes() { return lists.map(function (l) { return l.length; }).join('+'); }
            var seen = [sizes()], p = document.createElement('p');
            box.appendChild(p); seen.push(sizes()); document.body.appendChild(p); seen.push(sizes()); box.textContent = ''; seen.push(sizes(), lists[0][0].id); seen.join()
        """) == "2+3+2+2+2,2+4+3+3+3,2+3+2+3+2,2+0+0+1+0,a")
    }

    @Test func attributesDecideAboutLinksAndNames() {
        #expect(evaluate("""
            var links = document.links, a = document.createElement('a'), seen = []; box.appendChild(a); seen.push(links.length); a.setAttribute('href', '/x'); seen.push(links.length);
            a.id = 'late'; seen.push(links.late === a); a.removeAttribute('href'); seen.push(links.length);
            var fields = f.elements; fields.length; f.querySelector('input').setAttribute('type', 'image'); seen.push(fields.length, f.length); seen.join()
        """) == "0,1,true,0,3,3")
    }

    @Test func aListOfTheSameNodeIsTheSameObject() {
        #expect(evaluate("""
            [box.children === box.children, box.childNodes === box.childNodes, document.forms === document.forms, f.elements === f.elements, document.children === document.children,
              box.children === f.children, document.querySelectorAll('p') === document.querySelectorAll('p')].join()
        """) == "true,true,true,true,true,false,false")
    }

    @Test func removingWhileWalkingSkipsLikeInOtherBrowsers() {
        #expect(evaluate("box.replaceChildren(); for (var i = 0; i < 6; i++) box.appendChild(document.createElement('i')); var l = box.children; for (i = 0; i < l.length; i++) l[i].remove(); l.length") == 3)
    }

    @Test func aListOfARemovedNodeStillWorks() {
        #expect(evaluate("var l = box.children; box.remove(); [l.length, l[1].id, (l[0].remove(), l.length)].join()") == "2,b,1")
    }

    // MARK: - Cost

    @Test func styleChangesDoNotMakeAListLookAgain() {
        let page: LayoutTestPage = LayoutTestPage(html: "<body>\(String(repeating: "<p>x</p>", count: 5000))</body>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        let clock: ContinuousClock = ContinuousClock()
        let time: Duration = clock.measure({
            #expect(js.evaluate("""
                var l = document.getElementsByTagName('p'); for (var i = 0; i < 3000; i++) { l[0].setAttribute('title', i); l.length; }
                l[0].getAttribute('title') + ' ' + l.length
            """) == "2999 5000")
        })
        #expect(time < .seconds(3))
    }

    // MARK: - Helpers

    private func statement(_ code: String) -> String {
        guard let last: Range<String.Index> = code.range(of: "; ", options: .backwards), !code.hasSuffix("})") || code.hasPrefix("var") else { return "return " + code }
        return code[..<last.upperBound] + "return " + code[last.upperBound...]
    }

    private func evaluate(_ code: String) -> String? {
        return runtime().evaluate(code)
    }

    private func evaluate(_ code: String) -> Int? {
        return runtime().evaluate(code)
    }

    private func runtime() -> JSRuntime {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        Self.kept = page
        page.frame.js.run(script: "setUp", code: "var box = document.getElementById('box'), f = document.getElementById('f');")
        return page.frame.js
    }

    private static var kept: LayoutTestPage? = nil
}
