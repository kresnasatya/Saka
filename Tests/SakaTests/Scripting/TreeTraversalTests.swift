import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TreeTraversalTests {
    private static let html: String = "<html><head></head><body><div id=a><!--one--><p id=b>x<i id=c>y</i></p><p id=d></p></div><u id=e>z</u></body></html>"

    // MARK: - NodeIterator

    @Test(arguments: [
        ("all(document.createNodeIterator(a))", "a|one|b|x|c|y|d"), ("all(document.createNodeIterator(a, NodeFilter.SHOW_ELEMENT))", "a|b|c|d"), ("all(document.createNodeIterator(document, NodeFilter.SHOW_COMMENT))", "one"),
        ("all(document.createNodeIterator(document))", "document|html|head|body|a|one|b|x|c|y|d|e|z"), ("all(document.createNodeIterator(a, 1, function (n) { return n === b ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT; }))", "a|c|d"),
        ("all(document.createNodeIterator(a, 1, { acceptNode: function (n) { return n.id > 'b' ? 1 : 3; } }))", "c|d"), ("all(document.createNodeIterator(a, 0))", ""),
        ("var t = document.createNodeIterator(a, 1); t.nextNode(); t.nextNode(); [name(t.referenceNode), t.pointerBeforeReferenceNode, name(t.previousNode()), t.pointerBeforeReferenceNode, name(t.previousNode()), t.previousNode()].join()", "b,false,b,true,a,"),
        ("var t = document.createNodeIterator(a, 5, null); [t.root === a, t.whatToShow, t.filter, t.detach(), String(t), document.createNodeIterator(a).whatToShow].join()", "true,5,,,[object NodeIterator],4294967295"),
        ("var r = a.attachShadow({ mode: 'open' }); r.innerHTML = '<b id=s></b>'; all(document.createNodeIterator(a, 1)) + '/' + all(document.createNodeIterator(r, 1))", "a|b|c|d/s"),
    ])
    func anIteratorGoesThroughAllNodes(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test(arguments: [
        ("b.remove()", "one,false", "d"), ("b.replaceChildren()", "b,false", "d"), ("d.before(b)", "one,false", "b"), ("a.innerHTML = ''", "a,false", ""), ("a.textContent = 'q'", "a,false", "q"), ("e.append(b)", "one,false", "d"),
        ("d.remove()", "b,false", "x"), ("a.remove()", "b,false", "x"), ("t.previousNode(); b.remove()", "d,true", "d"), ("t.previousNode(); a.replaceChildren()", "a,false", ""),
    ])
    func anIteratorSurvivesRemovals(change: String, reference: String, next: String) {
        #expect(evaluate("var t = document.createNodeIterator(a); t.nextNode(); t.nextNode(); t.nextNode(); \(change); name(t.referenceNode) + ',' + t.pointerBeforeReferenceNode + '/' + name(t.nextNode())") == reference + "/" + next)
    }

    // MARK: - TreeWalker

    @Test(arguments: [
        ("all(document.createTreeWalker(a))", "one|b|x|c|y|d"), ("all(document.createTreeWalker(a, 1, function (n) { return n === b ? 2 : 1; }))", "d"), ("all(document.createTreeWalker(a, 1, function (n) { return n === b ? 3 : 1; }))", "c|d"),
        ("var w = document.createTreeWalker(a, 1); [w.firstChild(), w.nextSibling(), w.nextSibling(), w.previousSibling(), w.firstChild(), w.firstChild(), w.parentNode(), w.parentNode(), w.parentNode()].map(name).join()", "b,d,,b,c,,b,a,"),
        ("var w = document.createTreeWalker(a); w.currentNode = d; [w.previousNode(), w.previousNode(), w.previousNode(), w.previousNode(), w.previousNode(), w.previousNode(), w.previousNode()].map(name).join()", "y,c,x,b,one,a,"),
        ("var w = document.createTreeWalker(a, 1, function (n) { return n === b ? 3 : 1; }); [w.lastChild(), w.previousSibling(), w.nextSibling()].map(name).join()", "d,c,d"),
        ("var w = document.createTreeWalker(a); w.currentNode = e; [name(w.currentNode), name(w.nextNode()), name(w.nextNode()), String(w)].join()", "e,z,,[object TreeWalker]"),
    ])
    func aWalkerMovesFromNodeToNode(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    // MARK: - Mistakes

    @Test(arguments: [
        ("document.createNodeIterator()", "TypeError"), ("document.createNodeIterator({})", "TypeError"), ("document.createTreeWalker(a, 1, 5)", "TypeError"), ("new NodeIterator()", "TypeError"), ("new TreeWalker()", "TypeError"),
        ("document.createNodeIterator(a, 1, {}).nextNode()", "TypeError"), ("document.createNodeIterator(a, 1, function () { throw new RangeError('x'); }).nextNode()", "RangeError"),
        ("var t = document.createNodeIterator(a, 1, function () { t.nextNode(); }); t.nextNode()", "InvalidStateError"), ("document.createTreeWalker(a).currentNode = null", "TypeError"),
    ])
    func mistakesAreReported(code: String, expected: String) {
        #expect(evaluate("var found = 'none'; try { \(code); } catch (error) { found = error.name; } found") == expected)
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: """
            'abcde'.split('').forEach(function (id) { window[id] = document.getElementById(id); });
            function name(n) { return n === null ? '' : n === document ? 'document' : n.data || n.id || (n.tagName || 'node').toLowerCase(); }
            function all(t) { var found = [], n; while ((n = t.nextNode())) found.push(name(n)); return found.join('|'); }
            """)
        return withExtendedLifetime(page, { page.frame.js.evaluate("(0, eval)(`\(code)`)") })
    }
}
