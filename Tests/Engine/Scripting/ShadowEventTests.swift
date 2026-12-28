import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ShadowEventTests {
    // MARK: - The way of an event

    @Test func aComposedEventCrossesTheBorder() {
        #expect(evaluate(mode: "open", """
            watch([inside, root, host, document.body, document, window]);
            inside.dispatchEvent(new Event('x', { bubbles: true, composed: true })); seen.join(' ')
        """) == "inside:inside:2 root:inside:3 host:host:2 body:host:3 document:host:3 window:host:3")
    }

    @Test func anOrdinaryEventStaysInside() {
        #expect(evaluate(mode: "open", """
            watch([inside, root, host, window]); var event = new Event('x', { bubbles: true });
            inside.dispatchEvent(event); seen.push(String(event.target)); host.dispatchEvent(event); seen.push(event.target.id); seen.join(' ')
        """) == "inside:inside:2 root:inside:3 null host:host:2 window:host:3 host")
    }

    @Test func theHostIsATargetEvenWithoutBubbling() {
        #expect(evaluate(mode: "open", """
            watch([inside, root, host, document.body]); inside.dispatchEvent(new Event('x', { composed: true })); seen.join(' ')
        """) == "inside:inside:2 host:host:2")
    }

    @Test func theCaptureOrderGoesInwards() {
        #expect(evaluate(mode: "closed", """
            [inside, root, host, window].forEach(function (node) { node.addEventListener('x', function (event) { seen.push(nameOf(node) + event.eventPhase); }, true); });
            inside.dispatchEvent(new Event('x', { composed: true })); seen.join()
        """) == "window1,host2,root1,inside2")
    }

    @Test func nestedRootsEachHideTheirInside() {
        #expect(evaluate(mode: "open", """
            var inner = inside.attachShadow({ mode: 'open' }), deep = inner.appendChild(document.createElement('b')); deep.id = 'deep';
            watch([deep, inside, root, host]); deep.dispatchEvent(new Event('x', { bubbles: true, composed: true })); seen.join(' ')
        """) == "deep:deep:2 inside:inside:2 root:inside:3 host:host:2")
    }

    @Test func aRootHasNoHandlerAttributes() {
        let output: CapturedOutput = CapturedOutput()
        ScriptOutput.$write.withValue({ output.add($0) }, operation: {
            #expect(evaluate(mode: "open", """
                host.setAttribute('onx', 'seen.push("attribute")');
                inside.dispatchEvent(new Event('x', { bubbles: true, composed: true })); seen.join()
            """) == "attribute")
        })
        #expect(output.lines == [])
    }

    // MARK: - The path

    @Test(arguments: [("open", "inside root host body html document window|inside root host body html document window"), ("closed", "inside root host body html document window|host body html document window")])
    func aClosedRootHidesItsPart(mode: String, expected: String) {
        #expect(evaluate(mode: mode, """
            function path(event) { seen.push(event.composedPath().map(nameOf).join(' ')); }
            inside.addEventListener('x', path); host.addEventListener('x', path); var event = new Event('x', { composed: true });
            inside.dispatchEvent(event); seen.join('|') + event.composedPath().length
        """) == expected + "0")
    }

    // MARK: - The browser's own events

    @Test(arguments: [("click", "inside root host window"), ("keydown", "inside root host window"), ("focus", "inside host")])
    func inputCrossesTheBorder(type: String, expected: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=host></div>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "setUp", code: Self.setUp(mode: "closed") + "; watch([inside, root, host, window], '\(type)')")
        let inside: DOMRef = try #require(shadowIncludingTree(page.frame.nodes).first(where: { $0.element?.attributes["id"] == "inside" }))
        _ = js.dispatchEvent(type: type, el: inside)
        #expect(js.evaluate("seen.map(function (text) { return text.split(':')[0]; }).join(' ')") == expected)
    }

    @Test func aClickOnBareTextGoesToTheHost() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=host></div>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "setUp", code: Self.setUp(mode: "open") + "; root.textContent = 'bare'; watch([root, host], 'click')")
        let text: DOMRef = try #require(shadowIncludingTree(page.frame.nodes).first(where: { $0.text?.text == "bare" }))
        _ = js.dispatchEvent(type: "click", el: text)
        #expect(js.evaluate("seen.join(' ')") == "host:host:2")
    }

    // MARK: - Helpers

    private func evaluate(mode: String, _ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=host></div>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "setUp", code: Self.setUp(mode: mode))
        return js.evaluate(code)
    }

    private static func setUp(mode: String) -> String {
        return """
            var seen = [], host = document.getElementById('host'), root = host.attachShadow({ mode: '\(mode)' }), inside = root.appendChild(document.createElement('div')); inside.id = 'inside';
            function nameOf(node) { return node === root ? 'root' : node === document ? 'document' : node === window ? 'window' : node.id || node.tagName.toLowerCase(); }
            function watch(nodes, type) {
              nodes.forEach(function (node) { node.addEventListener(type || 'x', function (event) { seen.push(nameOf(node) + ':' + nameOf(event.target) + ':' + event.eventPhase); }); });
            }
            """
    }
}
