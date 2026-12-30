import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct OtherDocumentTests {
    private static let markup: String = "<title>other</title><body><a href=/x id=a name=n>l</a><img><form></form><script></script><p class=c>x</p></body>"

    // MARK: - Reading

    @Test(arguments: [
        ("[d.documentElement.tagName, d.head.tagName, d.body.tagName, d.title]", "HTML,HEAD,BODY,other"), ("[d.getElementById('a').textContent, d.getElementById('mine'), document.getElementById('a')]", "l,,"),
        ("[d.querySelector('.c').textContent, d.querySelectorAll('body *').length, d.querySelector('#mine'), document.querySelector('.c')]", "x,5,,"),
        ("[d.getElementsByTagName('p').length, d.getElementsByTagName('html').length, d.getElementsByName('n').length, document.getElementsByName('n').length]", "1,1,1,0"),
        ("[d.links.length, d.images.length, d.forms.length, d.scripts.length, d.links === d.links]", "1,1,1,1,true"), ("[document.links.length, document.images.length, document.forms.length, document.scripts.length]", "0,0,0,0"),
        ("[d.children.length, d.childElementCount, d.firstElementChild === d.documentElement, d.lastElementChild === d.documentElement, d.childNodes.length, d.firstChild === d.documentElement]", "1,1,true,true,1,true"),
        ("[d.nodeType, d.nodeName, d.nodeValue, d.textContent, d.ownerDocument, d.parentNode, d.parentElement, d.nextSibling, d.previousSibling]", "9,#document,,,,,,,"),
        ("[d.readyState, d.cookie === '', d.referrer === '', d.currentScript, d.defaultView, d.hidden, d.visibilityState]", "complete,true,true,,,true,hidden"),
        ("[d.elementFromPoint(1, 1), d.activeElement === d.body, d.styleSheets.length]", ",true,0"), ("[d.isConnected, d.body.isConnected, d.getRootNode() === d, d.body.getRootNode() === d]", "true,true,true,true"),
        ("[d.contains(d.body), d.contains(d), d.contains(document.body), document.contains(d.body), document.contains(d)]", "true,true,false,false,false"),
        ("[d.compareDocumentPosition(d.body), d.body.compareDocumentPosition(d), document.compareDocumentPosition(d) & 1, d.compareDocumentPosition(document) & 1]", "20,10,1,1"),
        ("[d.documentElement.parentNode === d, d.documentElement.parentElement, d.body.closest('html') === d.documentElement, d.body.matches('html body')]", "true,,true,true"),
        ("var w = d.createTreeWalker(d, NodeFilter.SHOW_ELEMENT), n = 0; while (w.nextNode()) n++; n", "9"), ("d.querySelector('p').innerText", "x"), ("d.doctype", "null"),
    ])
    func eachMemberAnswersForItsOwnDocument(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // MARK: - Changing

    @Test(arguments: [
        ("d.title = 'new'; [d.title, document.title === 'new', d.head.innerHTML]", "new,false,<title>new</title>"), ("d.querySelector('title').remove(); d.title = 'new'; d.head.innerHTML", "<title>new</title>"),
        ("d.head.remove(); d.title = 'new'; [d.title === '', d.head]", "true,"), ("d.cookie = 'a=1'; [d.cookie === '', document.cookie === '']", "true,true"),
        ("d.documentElement.remove(); [d.documentElement, d.body, d.head, d.title === '', d.childNodes.length]", ",,,true,0"),
        ("var r = d.documentElement; d.removeChild(r); d.appendChild(r); d.documentElement === r", "true"), ("d.replaceChild(d.createElement('b'), d.documentElement); d.documentElement.tagName", "B"),
        ("d.replaceChildren(d.createComment('c'), d.createElement('b')); [d.childNodes.length, d.firstChild.data, d.documentElement.tagName]", "2,c,B"),
        ("d.append(d.createComment('c')); d.prepend(d.createComment('b')); [d.firstChild.data, d.lastChild.data]", "b,c"), ("d.documentElement.before(d.createComment('b')); d.firstChild.data", "b"),
        ("d.insertBefore(d.createComment('b'), d.documentElement); d.firstChild.data", "b"), ("d.replaceChildren(); d.childNodes.length", "0"),
        ("var c = d.cloneNode(true); [c === d, c instanceof Document, c.title, c.body.ownerDocument === c, d.cloneNode().childNodes.length]", "false,true,other,true,0"),
        ("var log = []; d.addEventListener('x', function (e) { log.push(e.currentTarget === d, e.target.tagName); }); window.addEventListener('x', function () { log.push('window'); }); d.body.dispatchEvent(new Event('x', { bubbles: true })); log",
            "true,BODY"),
        ("var o = new MutationObserver(function () {}); o.observe(d, { childList: true, subtree: true }); d.body.append('x'); document.body.append('y'); o.takeRecords().length", "1"),
    ])
    func itCanBeChanged(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // DOM §4.2.3 "ensure pre-insert validity"
    @Test(arguments: [
        "d.appendChild(d.createElement('b'))", "d.appendChild(d.createTextNode('x'))", "d.append('x')", "d.prepend(d.createElement('b'))", "d.appendChild(document.implementation.createDocumentType('html', '', ''))",
        "d.documentElement.after(document.implementation.createDocumentType('html', '', ''))", "d.body.appendChild(document.implementation.createDocumentType('html', '', ''))", "d.body.appendChild(d)", "document.body.appendChild(d)",
        "d.replaceChildren(d.createElement('b'), d.createElement('i'))", "var f = d.createDocumentFragment(); f.append(d.createElement('b')); d.appendChild(f)", "d.replaceChild(d.createTextNode('x'), d.documentElement)",
        "d.insertBefore(d.createElement('b'), d.documentElement)", "d.documentElement.replaceWith('x')", "document.body.append(d)",
    ])
    func whatADocumentCannotHoldIsRefused(code: String) {
        #expect(Self.value(of: "var before = d.documentElement.outerHTML, name = 'none'; try { \(code); } catch (error) { name = error.name; } [name, d.childNodes.length, d.documentElement.outerHTML === before]") == "HierarchyRequestError,1,true")
    }

    // MARK: - Which document a node belongs to

    // DOM §4.4 "ownerDocument" and §4.5 "adopt"
    @Test(arguments: [
        ("[d.body, d.querySelector('p').firstChild, d.createElement('b'), d.createTextNode('x'), d.createComment('x'), d.createDocumentFragment(), d.createElementNS('http://www.w3.org/2000/svg', 'g')].every(function (n) { return n.ownerDocument === d; })", "true"),
        ("[document.body, document.createElement('b'), new Text('x')].every(function (n) { return n.ownerDocument === document; })", "true"),
        ("var p = d.querySelector('p'); p.remove(); [p.ownerDocument === d, p.firstChild.ownerDocument === d, p.isConnected]", "true,true,false"),
        ("var p = d.querySelector('p'), t = p.firstChild; p.textContent = ''; t.ownerDocument === d", "true"), ("var p = d.querySelector('p'); d.body.innerHTML = ''; p.ownerDocument === d", "true"),
        ("var p = d.querySelector('p'), t = p.firstChild, c = p.constructor; document.body.append(p); [p.ownerDocument === document, t.ownerDocument === document, p.constructor === c, p instanceof HTMLElement, d.querySelector('p')]", "true,true,true,true,"),
        ("var p = document.body.firstChild; d.body.append(p); p.remove(); [p.ownerDocument === d, document.body.childNodes.length]", "true,0"),
        ("var b = d.createElement('b'), i = d.createElement('i'); b.append(i); document.body.append(b); i.remove(); i.ownerDocument === document", "true"),
        ("var p = document.adoptNode(d.querySelector('p')); [p.ownerDocument === document, p.parentNode, d.querySelector('p')]", "true,,"), ("var p = d.adoptNode(document.body.firstChild); [p.ownerDocument === d, p.parentNode]", "true,"),
        ("var p = d.querySelector('p'), q = document.importNode(p, true); [q === p, q.ownerDocument === document, q.textContent, p.parentNode === d.body]", "false,true,x,true"),
        ("var q = d.importNode(document.body.firstChild, true); [q.ownerDocument === d, q.textContent, document.body.childNodes.length]", "true,mine,1"),
        ("var p = d.querySelector('p').cloneNode(true); [p.ownerDocument === d, p.firstChild.ownerDocument === d]", "true,true"), ("d.createTextNode('ab').splitText(1).ownerDocument === d", "true"),
        ("var h = d.createElement('div'), s = h.attachShadow({ mode: 'open' }); s.innerHTML = '<i></i>'; [s.ownerDocument === d, s.firstChild.ownerDocument === d]", "true,true"),
        ("var f = d.createDocumentFragment(); f.append('x'); document.body.append(f); f.ownerDocument === d", "true"),
    ])
    func aNodeKnowsItsDocument(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    @Test(arguments: [("document.adoptNode(d)", "NotSupportedError"), ("document.importNode(d)", "NotSupportedError"), ("d.adoptNode(document)", "NotSupportedError"), ("d.adoptNode()", "TypeError"), ("d.importNode({})", "TypeError")])
    func aDocumentCannotMove(code: String, expected: String) {
        #expect(Self.value(of: "var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == expected)
    }

    // HTML §7.2.4 and Web IDL §3.3.10: there is no Location to give the value to.
    @Test(arguments: [
        ("[d.location, d.cloneNode().location, document.implementation.createHTMLDocument('').location]", ",,"), ("[Object.keys(d).join(), 'location' in Document.prototype, document.location === location]", "location,false,true"),
        ("var name = 'none', old = location.href; try { d.location = '/x'; } catch (error) { name = error.name; } [name, location.href === old]", "TypeError,true"),
    ])
    func aDocumentMadeByAScriptHasNoLocation(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // DOM §4.5 "createCDATASection()"
    @Test(arguments: [("document.createCDATASection('x')", "NotSupportedError"), ("d.createCDATASection(']]>')", "NotSupportedError"), ("d.createCDATASection()", "TypeError"), ("Document.prototype.createCDATASection.call({}, 'x')", "TypeError")])
    func anHTMLDocumentHasNoCDATA(code: String, expected: String) {
        #expect(Self.value(of: "var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == expected)
    }

    // MARK: - Memory

    @Test func anUnusedDocumentIsFreedAndAUsedOneStays() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        js.run(script: "test", code: "var kept = document.implementation.createHTMLDocument('kept').createElement('b');")
        let held: [Int] = try js.engine.call("sweepNodes")
        let element: NodeID = try #require(held.map({ NodeID(raw: UInt32($0)) }).first(where: { page.frame.dom.tag(of: $0) == "b" }))
        let doc: NodeID = try #require(page.frame.dom.ownerDocument(of: element))
        let other: NodeID = page.frame.dom.createDocument()
        let freed: [NodeID] = page.frame.dom.release(keeping: [element])
        #expect(freed.contains(other))
        #expect(page.frame.dom.contains(doc) && page.frame.dom.ownerDocument(of: element) == doc)
    }

    // MARK: - The page

    @Test(arguments: [
        ("<!DOCTYPE html><p id=mine>mine</p>", "html,true,1"), ("<p id=mine>mine</p>", ",,1"),
    ])
    func thePageHasItsDoctype(html: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        #expect(JSRuntime(frame: page.frame).evaluate("var t = document.doctype; [t && t.name, t && t.parentNode === document && t.ownerDocument === document, document.childNodes.length].join()") == expected)
    }

    // MARK: - Helpers

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=mine>mine</p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.engine.setGlobal("__code", .string(code))
            js.engine.setGlobal("__markup", .string(markup))
            return js.evaluate("var d = new DOMParser().parseFromString(__markup, 'text/html'); String((0, eval)(__code))")
        })
    }
}
