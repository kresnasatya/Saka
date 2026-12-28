import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AdoptionTests {
    private static let setUp: String = """
        var d = w.document, box = document.getElementById('box'), e = document.createElement('div');
        e.innerHTML = '<p id="moved" class="a">one</p><!--two-->three'; e.setAttribute('data-n', '1'); box.appendChild(e);
        var p = e.firstChild;
    """

    // MARK: - What moves

    @Test(arguments: [
        ("d.body.appendChild(e) === e && d.body.lastChild === e", "true"), ("d.body.appendChild(e); [e.parentNode === d.body, e.firstChild === p, p.parentNode === e, box.lastChild === e]", "true,true,true,false"),
        ("d.body.appendChild(e); [e.ownerDocument === d, p.ownerDocument === d, e.isConnected, document.getElementById('moved'), d.getElementById('moved') === p].map(String)", "true,true,true,null,true"),
        ("d.body.appendChild(e); [e.outerHTML, e.dataset.n, p.className, p.textContent].join('|')", "<div data-n=\"1\"><p id=\"moved\" class=\"a\">one</p><!--two-->three</div>|1|a|one"),
        ("d.body.appendChild(e); [e instanceof w.HTMLDivElement, p instanceof w.HTMLParagraphElement, e.childNodes[1] instanceof w.Comment, e.nodeType]", "true,true,true,1"),
        ("d.body.insertBefore(e, d.body.firstChild); d.body.firstChild === e", "true"), ("d.body.append(e, 'x', p); [d.body.lastChild === p, p.previousSibling.data, e.childNodes.length]", "true,x,2"),
        ("var i = d.getElementById('inner'); d.body.replaceChild(e, i); [d.body.contains(i), e.parentNode === d.body]", "false,true"), ("d.body.replaceChildren(p); [d.body.children.length, d.body.firstChild === p]", "1,true"),
        ("var i = d.getElementById('inner'); i.before(p); i.after(e); [p.nextSibling === i, e.previousSibling === i]", "true,true"), ("d.getElementById('inner').replaceWith(e); d.body.firstElementChild === e", "true"),
        ("var f2 = document.createDocumentFragment(); f2.append(p, 'x'); d.body.appendChild(f2); [f2.childNodes.length, d.body.contains(p), f2.ownerDocument === document]", "0,true,true"),
        ("var t = document.createTextNode('t'); d.body.appendChild(t); t.data = 'u'; [d.body.lastChild === t, d.body.lastChild.data]", "true,u"),
        ("var i = d.getElementById('inner'); box.appendChild(i); [i.ownerDocument === document, d.getElementById('inner'), i instanceof HTMLParagraphElement].map(String)", "true,null,true"),
        ("d.body.appendChild(e); box.appendChild(e); [e.parentNode === box, e.firstChild === p, document.getElementById('moved') === p, e.ownerDocument === document, e instanceof HTMLDivElement]", "true,true,true,true,true"),
        ("e.mine = 5; d.body.appendChild(e); e.mine", "5"), ("[document.contains(d.body), d.body.contains(e)]", "false,false"),
        ("var s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); d.body.appendChild(s); s instanceof w.SVGElement", "true"),
    ])
    func aNodeMovesToAnotherDocument(code: String, expected: String) async throws {
        try await open { page in #expect(value(page, code) == expected) }
    }

    // DOM §4.5 "adoptNode()" and "importNode()"
    @Test(arguments: [
        ("d.adoptNode(e) === e && e.parentNode === null && e.ownerDocument === d && !box.contains(p)", "true"), ("document.adoptNode(e) === e && e.parentNode === null && e.ownerDocument === document", "true"),
        ("var c = d.importNode(e, true); [c === e, c.ownerDocument === d, c.innerHTML === e.innerHTML, e.parentNode === box, d.importNode(e).childNodes.length]", "false,true,true,true,0"),
        ("var g = document.createDocumentFragment(); g.append(p); d.adoptNode(g); [g.ownerDocument === d, g.firstChild === p]", "true,true"),
    ])
    func aDocumentTakesANode(code: String, expected: String) async throws {
        try await open { page in #expect(value(page, code) == expected) }
    }

    // MARK: - What a node keeps

    @Test(arguments: [
        ("var log = []; p.addEventListener('ping', function () { log.push('p'); }); e.onclick = function () { log.push('e'); }; d.body.appendChild(e); p.dispatchEvent(new w.Event('ping')); e.click(); e.onclick(); log", "p,e,e"),
        ("var log = 0, c = new AbortController(); p.addEventListener('ping', function () { log++; }, { signal: c.signal }); d.body.appendChild(e); c.abort(); p.dispatchEvent(new w.Event('ping')); log", "0"),
        ("var log = 0, f3 = function () { log++; }; p.addEventListener('ping', f3); d.body.appendChild(e); p.removeEventListener('ping', f3); p.dispatchEvent(new w.Event('ping')); log", "0"),
        ("var log = []; d.body.appendChild(e); d.addEventListener('ping', function (v) { log.push(v.target === p); }); p.dispatchEvent(new w.Event('ping', { bubbles: true })); log", "true"),
        ("var s = p.style; s.color = 'red'; d.body.appendChild(e); s.color = 'blue'; [p.style === s, p.getAttribute('style'), w.getComputedStyle(p).color]", "true,color: blue;,rgb(0, 0, 255)"),
        ("var a = p.getAttributeNode('id'), m = p.attributes; d.body.appendChild(e); a.value = 'new'; [p.id, p.getAttributeNode('id') === a, m.length, m.id === a]", "new,true,2,true"),
        ("var i = document.createElement('input'); i.type = 'checkbox'; i.checked = true; d.body.appendChild(i); i.checked", "true"), ("p.nonce = 'n'; d.body.appendChild(e); p.nonce", "n"),
        ("var r = e.attachShadow({ mode: 'closed' }); r.innerHTML = '<b>in</b>'; var b = r.firstChild; d.body.appendChild(e); [r.host === e, r.innerHTML, b.parentNode === r, e.shadowRoot, r instanceof w.ShadowRoot].map(String)", "true,<b>in</b>,true,null,true"),
        ("var l = p.classList; d.body.appendChild(e); l.add('b'); p.className", "a b"),
        ("var c = document.createElement('canvas'), x = c.getContext('2d'); d.body.appendChild(c); x.fillStyle = 'red'; c.getContext('2d').fillStyle === x.fillStyle", "true"),
    ])
    func aMovedNodeKeepsItsState(code: String, expected: String) async throws {
        try await open { page in #expect(value(page, code) == expected) }
    }

    @Test func anOldListDoesNotShowOtherNodes() async throws {
        try await open { page in
            #expect(value(page, "var list = e.childNodes, tags = e.getElementsByTagName('p'); d.body.appendChild(e); [list.length, tags.length, e.childNodes.length]") == "0,0,3")
        }
    }

    // MARK: - Scripts and frames

    @Test func aScriptRunsWhereItIsPutAndOnlyOnce() async throws {
        try await open { page in
            #expect(value(page, "var s = document.createElement('script'); s.textContent = 'window.runs = (window.runs || 0) + 1'; d.body.appendChild(s); [w.runs, window.runs].map(String)") == "1,undefined")
            #expect(value(page, "document.body.appendChild(s); d.body.appendChild(s); [w.runs, window.runs].map(String)") == "1,undefined")
        }
    }

    @Test func aMovedStylesheetCountsInItsNewPage() async throws {
        try await open { page in
            #expect(value(page, "var s = document.createElement('style'); s.textContent = 'p { color: rgb(1, 2, 3) }'; box.appendChild(s); var before = getComputedStyle(p).color; d.body.appendChild(s); [before, getComputedStyle(p).color, w.getComputedStyle(d.getElementById('inner')).color]")
                == "rgb(1, 2, 3),rgb(0, 0, 0),rgb(1, 2, 3)")
        }
    }

    @Test func aNodeMovesIntoAFrameThatWasJustMade() async throws {
        try await open { page in
            #expect(value(page, "var n = document.createElement('iframe'); box.appendChild(n); n.contentDocument.body.appendChild(e); [n.contentDocument.body.firstChild === e, e.ownerDocument === n.contentDocument]") == "true,true")
        }
    }

    @Test func aFrameMovedIntoItselfIsRefused() async throws {
        try await open { page in
            #expect(value(page, "[nameOf(function () { d.body.appendChild(f); }), nameOf(function () { d.body.append(box); }), f.contentWindow === w, box.contains(f)]") == "NotSupportedError,NotSupportedError,true,true")
            #expect(value(page, "document.body.appendChild(e) === e") == "true")
        }
    }

    // MARK: - Refusing

    @Test(arguments: [
        ("d.body.removeChild(e)", "NotFoundError"), ("d.body.insertBefore(d.createElement('b'), e)", "NotFoundError"), ("d.getElementById('inner').firstChild.appendChild(e)", "HierarchyRequestError"),
        ("d.appendChild(e)", "HierarchyRequestError"), ("d.body.appendChild({ handle: 1 })", "TypeError"), ("d.body.appendChild(document)", "TypeError"), ("d.adoptNode(document)", "NotSupportedError"),
        ("d.adoptNode(e.attachShadow({ mode: 'open' }))", "HierarchyRequestError"), ("d.body.appendChild(document.documentElement)", "NotSupportedError"), ("d.adoptNode()", "TypeError"), ("d.adoptNode({})", "TypeError"),
    ])
    func aWrongMoveChangesNothing(code: String, expected: String) async throws {
        try await open { page in
            #expect(value(page, "[nameOf(function () { \(code); }), e.parentNode === box, e.ownerDocument === document, p.id]") == "\(expected),true,true,moved")
        }
    }

    // MARK: - Memory

    @Test func movedNodesDoNotPileUp() async throws {
        try await open { page in
            #expect(value(page, "for (var i = 0; i < 2000; i++) { d.body.appendChild(e); box.appendChild(e); } [e.firstChild === p, p.id, d.getElementById('inner').textContent, document.getElementById('f') === f]") == "true,moved,inner text,true")
        }
    }

    // MARK: - Helpers

    private func open(_ check: (IframePage) async throws -> Void) async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "test", code: Self.setUp)
            try await check(page)
        }
    }

    private func value(_ page: IframePage, _ code: String) -> String? {
        page.outer.engine.setGlobal("__code", .string(code))
        return page.outer.evaluate("(function () { try { return String((0, eval)(__code)); } catch (error) { return error.name + ': ' + error.message; } })()")
    }
}
