import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NodeInterfaceTests {
    private static let html: String = """
        <p id=p>x<!--c--></p><script id=s src=/a.js></script><h2></h2><b></b><xmp></xmp><blink></blink><my-card></my-card><foo></foo><svg><path></path><foreignObject><i></i></foreignObject></svg><math><mi></mi></math>
    """

    // MARK: - Classes

    // HTML §3.2.2 "element interface"
    @Test(arguments: [
        ("'p'", "HTMLParagraphElement"), ("'script'", "HTMLScriptElement"), ("'h2'", "HTMLHeadingElement"), ("'b'", "HTMLElement"), ("'xmp'", "HTMLPreElement"),
        ("'blink'", "HTMLUnknownElement"), ("'my-card'", "HTMLElement"), ("'foo'", "HTMLUnknownElement"), ("'svg'", "SVGElement"), ("'path'", "SVGElement"), ("'i'", "HTMLElement"),
        ("'math'", "MathMLElement"), ("'mi'", "MathMLElement"), ("'html'", "HTMLHtmlElement"), ("'body'", "HTMLBodyElement"),
    ])
    func eachElementHasItsClass(selector: String, expected: String) {
        #expect(evaluate("var e = document.querySelector(\(selector)); [e.constructor.name, Object.prototype.toString.call(e), Object.getPrototypeOf(e) === window[e.constructor.name].prototype].join()")
            == "\(expected),[object \(expected)],true")
    }

    @Test(arguments: [
        ("document.createElement('video')", "HTMLVideoElement HTMLMediaElement HTMLElement Element Node EventTarget"),
        ("document.createElement('SCRIPT')", "HTMLScriptElement HTMLElement Element Node EventTarget"),
        ("document.createElement('svg')", "HTMLUnknownElement HTMLElement Element Node EventTarget"),
        ("document.createElementNS('http://www.w3.org/2000/svg', 'path')", "SVGElement Element Node EventTarget"),
        ("document.createElementNS('http://www.w3.org/1998/Math/MathML', 'mi')", "MathMLElement Element Node EventTarget"),
        ("document.createElementNS('http://www.w3.org/1999/xhtml', 'div')", "HTMLDivElement HTMLElement Element Node EventTarget"),
        ("document.createElementNS(null, 'div')", "Element Node EventTarget"),
        ("document.getElementById('p').firstChild", "Text CharacterData Node EventTarget"), ("document.getElementById('p').childNodes[1]", "Comment CharacterData Node EventTarget"),
        ("document", "Document Node EventTarget"),
    ])
    func classesBuildOnEachOther(code: String, expected: String) {
        #expect(evaluate("""
            var names = []; for (var at = Object.getPrototypeOf(\(code)); at !== Object.prototype; at = Object.getPrototypeOf(at)) names.push(at.constructor.name); names.join(' ')
        """) == expected)
    }

    @Test func theRunningScriptIsAScript() {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "inline", code: "var isScript = document.currentScript instanceof HTMLScriptElement;", element: page.firstElement(id: "s")?.id)
        #expect(js.evaluate("isScript && !(document.getElementById('p') instanceof HTMLScriptElement)") == true)
    }

    @Test(arguments: [
        "new Node()", "new Element()", "new HTMLElement()", "new HTMLDivElement()", "HTMLDivElement()", "new CharacterData()", "Node.prototype.nodeType", "Element.prototype.id", "HTMLScriptElement.prototype.src",
        "Document.prototype.body", "Document.prototype.createElement('p')", "document.getElementById('p').appendChild(document)", "Text.prototype.data",
    ])
    func wrongUsesThrow(code: String) {
        #expect(evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == "TypeError")
    }

    // MARK: - Members

    @Test func membersAreOnlyWhereTheyBelong() {
        #expect(evaluate("""
            var p = document.getElementById('p'), s = document.getElementById('s'), text = p.firstChild, path = document.querySelector('path');
            ['src' in p, 'src' in s, 'getContext' in p, 'getContext' in document.createElement('canvas'), 'contentWindow' in p, 'contentWindow' in document.createElement('iframe'),
              'href' in p, 'href' in document.createElement('a'), 'media' in p, 'media' in document.createElement('link'), 'text' in p, 'text' in s,
              'getAttribute' in text, 'data' in text, 'data' in p, 'style' in path, 'dataset' in path, 'onclick' in path, 'onclick' in text, 'getAttribute' in document, 'querySelector' in document].join()
        """) == "false,true,false,true,false,true,false,true,false,true,false,true,false,true,false,true,true,true,false,false,true")
    }

    @Test func aMemberCanBeReplacedForOneKindOfElement() {
        #expect(evaluate("""
            Object.getOwnPropertyDescriptor(HTMLScriptElement.prototype, 'src').get.call(document.getElementById('s')).slice(-5) + ' ' +
            (HTMLParagraphElement.prototype.hello = function () { return this.id; }, document.getElementById('p').hello()) + ' ' + typeof document.getElementById('s').hello
        """) == "/a.js p undefined")
    }

    @Test func textAndCommentsCanBeMade() {
        #expect(evaluate("""
            var p = document.getElementById('p'), t = new Text('a'), c = new Comment('b'), u = document.createTextNode('<i>'), d = document.createComment(5);
            [t, c, u, d].forEach(function (n) { p.appendChild(n); });
            [t instanceof Text, c instanceof Comment, t.data, c.data, u.data, d.data, new Text().data === '', p.textContent, p.childNodes.length, t.parentNode === p, (t.remove(), t.parentNode)].map(String).join('|')
        """) == "true|true|a|b|<i>|5|true|xa<i>|6|true|null")
    }

    @Test func theKindsOfNodesHaveNames() {
        #expect(evaluate("""
            var names = ['ELEMENT', 'ATTRIBUTE', 'TEXT', 'CDATA_SECTION', 'ENTITY_REFERENCE', 'ENTITY', 'PROCESSING_INSTRUCTION', 'COMMENT', 'DOCUMENT', 'DOCUMENT_TYPE', 'DOCUMENT_FRAGMENT', 'NOTATION'];
            var p = document.getElementById('p'); Node.TEXT_NODE = 9;
            [names.map(function (n) { return Node[n + '_NODE']; }).join(''), names.map(function (n) { return p[n + '_NODE']; }).join(''), p.nodeType === Node.ELEMENT_NODE, p.firstChild.nodeType === Node.TEXT_NODE,
              document.nodeType === document.DOCUMENT_NODE].join()
        """) == "123456789101112,123456789101112,true,true,true")
    }

    // MARK: - Document

    @Test func theDocumentIsTheTopOfTheTree() {
        #expect(evaluate("""
            var root = document.documentElement;
            [document.nodeType, root.parentNode === document, document.childNodes.length, document.firstChild === root, document.children[0] === root, document.firstElementChild === root,
              document.parentNode, document.nextSibling, document.textContent, document.createElement('p').parentNode].map(String).join()
        """) == "9,true,1,true,true,true,null,null,null,null")
    }

    @Test(arguments: [
        ("document.appendChild(document.createElement('p'))", "HierarchyRequestError"), ("document.insertBefore(new Text('x'), document.firstChild)", "HierarchyRequestError"),
        ("document.appendChild(new Comment('x'))", "NotSupportedError"), ("document.removeChild(document.createElement('p'))", "NotFoundError"),
        ("document.documentElement.remove()", "NotSupportedError"), ("document.replaceChildren()", "NotSupportedError"), ("new Document()", "NotSupportedError"), ("document.appendChild({})", "TypeError"),
    ])
    func theDocumentKeepsItsRoot(code: String, expected: String) {
        #expect(evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name + (document.documentElement !== null)") == expected + "true")
    }

    @Test func eventsStillReachTheDocumentAndTheWindow() {
        #expect(evaluate("""
            var seen = [], p = document.getElementById('p');
            [p, document.documentElement, document, window].forEach(function (target, index) { target.addEventListener('x', function () { seen.push(index); }); });
            p.dispatchEvent(new Event('x', { bubbles: true })); document.dispatchEvent(new Event('x', { bubbles: true })); document.createElement('p').dispatchEvent(new Event('x', { bubbles: true }));
            seen.join('')
        """) == "012323")
    }

    @Test func aFrameHasItsOwnClasses() async throws {
        try await IframePage.open(.sameOrigin, files: ["/inner": "<iframe id=g></iframe>"]) { page in
            #expect(page.inner.evaluate("""
                var other = document.getElementById('g').contentWindow;
                [other.document instanceof other.Document, other.document instanceof Document, other.document.body instanceof other.HTMLBodyElement, other.HTMLBodyElement !== HTMLBodyElement].join()
            """) == "true,false,true,true")
        }
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        return JSRuntime(frame: page.frame).evaluate(code)
    }
}
