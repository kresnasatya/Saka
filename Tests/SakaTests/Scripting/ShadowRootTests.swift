import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ShadowRootTests {
    private static let html: String = "<div id=host><p id=light>light</p></div><p id=after>after</p>"

    // MARK: - Attaching

    @Test(arguments: [("open", "true"), ("closed", "false")])
    func onlyAnOpenRootCanBeSeenFromOutside(mode: String, isVisible: String) {
        #expect(evaluate("""
            var root = host.attachShadow({ mode: '\(mode)' });
            [root instanceof ShadowRoot, root instanceof DocumentFragment, root.host === host, root.mode, root.nodeType, root.parentNode, host.shadowRoot === root, host.childNodes.length,
              String(root), document.createElement('p').shadowRoot].map(String).join()
        """) == "true,true,true,\(mode),11,null,\(isVisible),1,[object ShadowRoot],null")
    }

    @Test(arguments: [
        ("host.attachShadow({ mode: 'open' }); host.attachShadow({ mode: 'open' })", "NotSupportedError"), ("host.attachShadow({ mode: 'closed' }); host.attachShadow({ mode: 'closed' })", "NotSupportedError"),
        ("host.attachShadow()", "TypeError"), ("host.attachShadow({})", "TypeError"), ("host.attachShadow({ mode: 'other' })", "TypeError"),
        ("tryOn('input')", "NotSupportedError"), ("tryOn('a')", "NotSupportedError"), ("tryOn('iframe')", "NotSupportedError"), ("tryOn('font-face')", "NotSupportedError"),
        ("tryOn('section')", "none"), ("tryOn('my-widget')", "none"), ("tryOn('body')", "none"), ("host.innerHTML = '<svg><circle/></svg>'; host.firstChild.attachShadow({ mode: 'open' })", "NotSupportedError"),
        ("new ShadowRoot()", "TypeError"), ("Element.prototype.attachShadow.call(document, { mode: 'open' })", "TypeError"),
        ("var root = host.attachShadow({ mode: 'open' }); root.appendChild(host)", "HierarchyRequestError"), ("document.body.appendChild(host.attachShadow({ mode: 'open' }))", "HierarchyRequestError"),
    ])
    func whatCannotHaveARootSaysWhy(code: String, expected: String) {
        #expect(evaluate("""
            function tryOn(tag) { document.createElement(tag).attachShadow({ mode: 'open' }); }
            var name = 'none'; try { \(code); } catch (error) { name = error.name; } name
        """) == expected)
    }

    // MARK: - Contents

    @Test func aRootHoldsATreeOfItsOwn() {
        #expect(evaluate("""
            var root = host.attachShadow({ mode: 'open' }); root.innerHTML = '<b id=inner>one</b>'; root.append(document.createElement('i'), 'text');
            var b = root.querySelector('b');
            [root.innerHTML, root.textContent, b === root.getElementById('inner'), b.parentNode === root, root.querySelectorAll('*').length,
              document.getElementById('inner'), document.querySelector('b'), host.querySelector('b'), host.innerHTML, host.textContent, root.getElementById('light')].map(String).join('|')
        """) == "<b id=\"inner\">one</b><i></i>text|onetext|true|true|2|null|null|null|<p id=\"light\">light</p>|light|null")
    }

    @Test func aNodeKnowsItsRootAndWhetherItIsInThePage() {
        #expect(evaluate("""
            var root = host.attachShadow({ mode: 'closed' }), b = root.appendChild(document.createElement('b')), loose = document.createElement('div'), seen = [];
            seen.push(b.isConnected, root.isConnected, document.isConnected, loose.isConnected, b.getRootNode() === root, b.getRootNode({ composed: true }) === document, host.getRootNode() === document, loose.getRootNode() === loose);
            host.remove(); seen.push(b.isConnected, b.getRootNode({ composed: true }) === host, document.getRootNode() === document); seen.join()
        """) == "true,true,true,false,true,true,true,true,false,true,true")
    }

    // MARK: - Memory

    @Test func aRootLivesAsLongAsItsHost() throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        let before: Int = page.frame.dom.liveCount
        js.run(script: "test", code: "(function () { var root = document.getElementById('host').attachShadow({ mode: 'open' }); root.innerHTML = '<b>kept</b>'; })()")
        #expect(page.frame.dom.release(keeping: []).isEmpty)
        #expect(js.evaluate("document.getElementById('host').shadowRoot.innerHTML") == "<b>kept</b>")
        #expect(page.frame.dom.liveCount == before + 3)
        js.run(script: "test", code: "document.getElementById('host').remove()")
        #expect(page.frame.dom.release(keeping: []).count == 6)
        #expect(page.frame.dom.liveCount == before - 3)
    }

    @Test func holdingANodeInsideKeepsTheHost() throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        js.run(script: "test", code: """
            var held = (function () { var host = document.getElementById('host'), root = host.attachShadow({ mode: 'closed' }); host.remove(); return root.appendChild(document.createElement('b')); })();
        """)
        js.sweepNodes()
        #expect(js.evaluate("held.getRootNode().host.id + held.getRootNode().mode") == "hostclosed")
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "helpers", code: "var host = document.getElementById('host');")
        return js.evaluate(code)
    }
}
