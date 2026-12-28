import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NodeNameTests {
    // DOM §4.4 "nodeName" and "nodeValue"
    @Test(arguments: [
        ("[p.nodeName, t.nodeName, c.nodeName, document.nodeName, document.createDocumentFragment().nodeName, p.attachShadow({ mode: 'open' }).nodeName, p.getAttributeNode('id').nodeName]", "P,#text,#comment,#document,#document-fragment,#document-fragment,id"),
        ("var s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); [s.nodeName, document.createElement('My-Tag').nodeName, document.documentElement.nodeName]", "svg,MY-TAG,HTML"),
        ("[p.nodeValue, document.nodeValue, document.createDocumentFragment().nodeValue, t.nodeValue, c.nodeValue].map(String)", "null,null,null,one,c"),
        ("t.nodeValue = 'two'; c.nodeValue = null; [p.innerHTML, t.data]", "two<!---->,two"), ("p.nodeValue = 'x'; document.nodeValue = 'x'; p.innerHTML", "one<!--c-->"),
        ("['nodeName', 'nodeValue'].map(function (name) { return typeof Object.getOwnPropertyDescriptor(Node.prototype, name).get.call(t); })", "string,string"),
        ("['nodeName', 'nodeValue'].map(function (name) { try { return Node.prototype[name]; } catch (error) { return error.name; } })", "TypeError,TypeError"),
        ("var o = new MutationObserver(function () {}); o.observe(t, { characterDataOldValue: true }); t.nodeValue = 'x'; o.takeRecords()[0].oldValue", "one"),
    ])
    func everyNodeHasANameAndMaybeAValue(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"p\">one<!--c--></p>", rules: "")
        withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.engine.setGlobal("__code", .string(code))
            #expect(js.evaluate("var p = document.getElementById('p'), t = p.firstChild, c = p.childNodes[1]; String((0, eval)(__code))") == expected)
        })
    }
}
