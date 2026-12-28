import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DocumentFragmentTests {
    private static let html: String = "<div id=box><p id=a>a</p><p id=b>b</p></div><div id=other><i id=i>i</i></div>"

    // MARK: - Fragments

    @Test func aFragmentGivesItsChildrenAway() {
        #expect(evaluate("""
            var f = document.createDocumentFragment(), box = $('box'), first = f.appendChild(document.createElement('b')); f.appendChild(new Text('t'));
            var seen = [f.nodeType, f instanceof DocumentFragment, f instanceof Node, f.childNodes.length, f.textContent, first.parentNode === f, f.parentNode];
            var back = box.insertBefore(f, $('b'));
            seen.push(back === f, f.childNodes.length, shape(box)); box.appendChild(f); seen.push(shape(box)); seen.map(String).join('|')
        """) == "11|true|true|2|t|true|null|true|0|p#a b \"t\" p#b|p#a b \"t\" p#b")
    }

    @Test func aFragmentCanBeSearched() {
        #expect(evaluate("""
            var f = new DocumentFragment(); f.append($('box'), 'x'); f.append($('i'));
            [f.querySelector('p').id, f.querySelectorAll('p').length, f.getElementById('b') === f.querySelector('#b'), f.getElementById('none'), f.children.length, f.firstElementChild.id,
              document.getElementById('b'), f.replaceChildren(), f.childNodes.length].map(String).join()
        """) == "a,2,true,null,2,box,null,undefined,0")
    }

    @Test func anEmptyIDIsNeverFound() {
        #expect(evaluate("var f = document.createDocumentFragment(); $('box').id = ''; var seen = [document.getElementById('')]; f.append($('b').parentNode); seen.concat(f.getElementById('')).map(String).join()") == "null,null")
    }

    // MARK: - Adding and replacing

    @Test(arguments: [
        ("$('box').append('x', document.createElement('b'), 5)", #"p#a p#b "x" b "5""#), ("$('box').append()", "p#a p#b"), ("$('box').prepend('x', $('b'))", #""x" p#b p#a"#),
        ("$('b').before('x', $('i'))", #"p#a "x" i#i p#b"#), ("$('a').after('x')", #"p#a "x" p#b"#), ("$('a').after($('b'), 'x')", #"p#a p#b "x""#), ("$('b').before($('a'))", "p#a p#b"),
        ("$('a').replaceWith('x', $('i'))", #""x" i#i p#b"#), ("$('a').replaceWith()", "p#b"), ("$('a').replaceWith($('b'), $('a'))", "p#b p#a"), ("$('b').replaceWith($('b'))", "p#a p#b"),
        ("$('box').replaceChildren('x', fragment('b', 'i'))", #""x" b i"#), ("$('box').insertBefore($('a'), $('a'))", "p#a p#b"), ("$('box').insertBefore($('b'), $('a'))", "p#b p#a"),
        ("$('box').append(fragment('b', 'i'), 'x')", #"p#a p#b b i "x""#), ("document.createElement('p').before('x')", "p#a p#b"), ("$('a').firstChild.replaceWith('new'); $('a').after($('a').firstChild)", #"p#a "new" p#b"#),
        ("$('box').replaceChild($('i'), $('a'))", "i#i p#b"), ("$('box').replaceChild(fragment('b', 'u'), $('b'))", "p#a b u"), ("$('box').replaceChild($('b'), $('a'))", "p#b"),
    ])
    func nodesGoWhereTheyShould(code: String, expected: String) {
        #expect(evaluate("\(code); shape($('box'))") == expected)
    }

    @Test(arguments: [
        ("$('a').appendChild($('box'))", "HierarchyRequestError"), ("$('a').firstChild.appendChild($('b'))", "HierarchyRequestError"),
        ("$('box').insertBefore($('i'), $('other'))", "NotFoundError"), ("$('box').replaceChild($('i'), $('other'))", "NotFoundError"), ("$('box').replaceChildren($('box'))", "HierarchyRequestError"),
        ("var f = new DocumentFragment(); f.appendChild(f)", "HierarchyRequestError"), ("$('box').appendChild('x')", "TypeError"), ("$('box').insertBefore($('i'))", "TypeError"), ("document.append('x')", "HierarchyRequestError"),
    ])
    func whatCannotBeIsRefusedAndChangesNothing(code: String, expected: String) {
        #expect(evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name + ' ' + shape($('box')) + ' ' + shape($('other'))") == expected + " p#a p#b i#i")
    }

    // MARK: - In the page

    @Test func scriptsInAFragmentRunOnceAllNodesAreThere() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var seen = [], f = document.createDocumentFragment();
                ['one', 'two'].forEach(function (id) { var s = document.createElement('script'); s.textContent = "seen.push('" + id + "' + document.querySelectorAll('u').length)"; f.append(s, document.createElement('u')); });
                document.body.append(f);
            """)
            #expect(js.evaluate("seen.join()") == "one2,two2")
        }
    }

    @Test func theLayoutFollows() throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "html { width: 600px; } body, div, p { display: block; }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: """
            var f = document.createDocumentFragment();
            for (var i = 0; i < 3; i++) { var p = document.createElement('p'); p.textContent = 'new ' + i; f.append(p); }
            document.getElementById('b').before(f); document.getElementById('a').after('text', document.getElementById('i')); document.getElementById('b').replaceWith('end');
        """)
        page.frame.render()
        expectIncrementalMatchesFull(page)
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "helpers", code: """
            function $(id) { return document.getElementById(id); }
            function shape(node) { return Array.from(node.childNodes).map(function (n) { return n.nodeType === 3 ? JSON.stringify(n.data) : n.tagName.toLowerCase() + (n.id ? '#' + n.id : ''); }).join(' '); }
            function fragment() { var f = document.createDocumentFragment(); Array.from(arguments).forEach(function (tag) { f.appendChild(document.createElement(tag)); }); return f; }
        """)
        return js.evaluate(code)
    }
}
