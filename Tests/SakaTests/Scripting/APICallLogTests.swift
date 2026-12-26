import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct APICallLogTests {
    @Test(arguments: [
        ("document.createElement('p')", [#"document.createElement("p") → <p>"#]),
        ("document.readyState", [#"document.readyState → "loading""#]),
        ("document.getElementById('p').id = 'x'", [#"document.getElementById("p") → <p>"#, #"<p>.id = "x""#]),
        ("btoa('a')", [#"btoa("a") → "YQ==""#]), ("new MessageChannel()", ["new MessageChannel() → object"]),
        ("window.parent", ["window.parent → window"]), ("location.href", ["window.location → object", #"location.href → "https://example.com/""#]),
        ("new PerformanceObserver(function () {}).observe({ type: 'mark' })", ["new PerformanceObserver(function) → object", "performanceObserver.observe(object) → undefined"]),
        ("new URL('https://a.example/?a=1').searchParams.get('a')", [#"new URL("https://a.example/?a=1") → object"#, "url.searchParams → object", #"params.get("a") → "1""#]),
        ("navigator.platform", ["window.navigator → object", #"navigator.platform → "MacIntel""#]), ("navigator.javaEnabled()", ["window.navigator → object", "navigator.javaEnabled() → false"]),
        ("PerformanceObserver.supportedEntryTypes", ["PerformanceObserver.supportedEntryTypes → Array(4)"]),
        ("performance.now; [1, null, undefined, true, function () {}].forEach(function (x) { document.x = x; })", []),
        ("setTimeout(function () {}, 5, [1, 2], null)", ["setTimeout(function, 5, Array(2), null) → 1"]),
        ("btoa('" + String(repeating: "a", count: 200) + "').length", [
            "btoa(\"" + String(repeating: "a", count: 80) + "…\" 200) → \"" + String(repeating: "YWFh", count: 20) + "…\" 268",
        ]),
    ])
    func eachCallIsOneLine(code: String, expected: [String]) {
        #expect(lines(code) == expected)
    }

    @Test func whatACallSetsOffIsShownInsideIt() {
        let found: [String] = lines("""
            var p = document.getElementById('p');
            p.addEventListener('x', function () { btoa('in'); });
            p.dispatchEvent(new Event('x'));
        """)
        #expect(found.prefix(4) == [
            #"document.getElementById("p") → <p>"#, #"<p>.addEventListener("x", function) → undefined"#, #"new Event("x") → object"#,
            "<p>.dispatchEvent(object) {",
        ])
        #expect(found.contains(#"  btoa("in") → "aW4=""#))
        #expect(found.last == "} → true")
    }

    @Test func anErrorIsShownAlsoWhenThePageHidesIt() {
        #expect(lines("try { document.body.removeChild(document.getElementById('p').firstChild); } catch (error) {}").last
            == "<body>.removeChild(#text) threw NotFoundError: The node is not a child of this node.")
    }

    @Test func theSameCallAgainAndAgainIsCounted() {
        #expect(lines("for (var i = 0; i < 100; i++) btoa('a'); btoa('b')")
            == [#"btoa("a") → "YQ==""#, "(the same 99 more times)", #"btoa("b") → "Yg==""#])
    }

    @Test func timersAndTheirCallsAreShown() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            var found: [String] = []
            let js: JSRuntime = JSRuntime(frame: tab.rootFrame, calls: APICallLog(output: { found.append($0) }))
            tab.rootFrame.setJSRuntime(js)
            js.run(script: "test", code: "setTimeout(function () { btoa('a'); }, 1)")
            #expect(await ScriptedSite.wait({ found.count == 4 }))
            #expect(found == ["setTimeout(function, 1) → 1", "timer {", #"  btoa("a") → "YQ==""#, "} → undefined"])
        }
    }

    @Test func aPageWorksTheSameWhileItIsLogged() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"p\">x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame, calls: APICallLog(output: { _ in }))
        #expect(js.evaluate("""
            var p = document.getElementById('p'), heard = 0;
            addEventListener('y', function (event) { if (event.target === window) heard++; });
            dispatchEvent(new Event('y'));
            p.onclick = function () { heard++; };
            p.dispatchEvent(new CustomEvent('click', { detail: 1 }));
            class Mine extends Event {}
            [heard, new Event('x') instanceof Event, new Mine('x') instanceof Mine, setTimeout.name, typeof setTimeout, p instanceof Node,
                Object.keys(p).length, document.createElement.length, new URL('https://a.test/b').pathname].join()
        """) == "2,true,true,setTimeout,function,true,0,1,/b")
    }

    // Web IDL §3.7.1 and §3.7.3: a class, its parent, and its prototype point at each other.
    @Test(arguments: [
        "new Event('x').constructor === Event", "new PointerEvent('x').constructor === PointerEvent", "document.getElementById('p').constructor === HTMLParagraphElement",
        "Object.getPrototypeOf(PointerEvent) === MouseEvent && Object.getPrototypeOf(MouseEvent) === UIEvent && Object.getPrototypeOf(Event) === Function.prototype",
        "Object.getOwnPropertyDescriptor(Event.prototype, 'constructor').enumerable === false", "class Mine extends MouseEvent {}; new Mine('x').constructor === Mine",
        "Object.getOwnPropertyDescriptor(AbortSignal.prototype, 'aborted').get.name === 'get aborted'", "URL.prototype.constructor === URL && document.constructor === Document",
    ])
    func classesLookTheSameWhileTheyAreLogged(code: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"p\">x</p>", rules: "")
        for calls: APICallLog? in [nil, APICallLog(output: { _ in })] {
            #expect(JSRuntime(frame: page.frame, calls: calls).evaluate("String((0, eval)(`\(code)`))") == "true")
        }
    }

    @Test func mouseEventsAreShown() {
        #expect(lines("var e = new PointerEvent('x', { clientX: 3, pointerType: 'pen' }); e.clientX; e.detail; e.pointerType").suffix(3)
            == ["event.clientX → 3", "event.detail → 0", #"event.pointerType → "pen""#])
    }

    @Test func aCrashIsShownWhereItHappens() {
        let found: [String] = lines("addEventListener('x', function () { btoa('a'); throw new TypeError(); }); dispatchEvent(new Event('x')); btoa('b')")
        let shown: [String] = found.filter({ $0.contains("btoa") || $0.contains("crashed") || $0.hasPrefix("}") })
        #expect(shown.map({ String($0.prefix(29)) }) == [#"  btoa("a") → "YQ==""#, "  x event crashed: TypeError ", "} → true", #"btoa("b") → "Yg==""#])
        #expect(found.last == #"btoa("b") → "Yg==""#)
    }

    @Test func missingFeaturesAreShownBetweenTheCalls() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        var calls: [String] = []
        var missing: [String] = []
        let js: JSRuntime = JSRuntime(
            frame: page.frame, missingAPIs: MissingAPILog(output: { missing.append($0) }), calls: APICallLog(output: { calls.append($0) })
        )
        js.run(script: "test", code: "btoa('a'); typeof WebTransport; document.fonts; btoa('b'); window.closed; new XMLHttpRequest()")
        #expect(calls.filter({ !$0.hasPrefix("(the same") }) == [
            #"btoa("a") → "YQ==""#, "missing WebTransport", "missing document.fonts", #"btoa("b") → "Yg==""#, "window.closed → false",
            "new XMLHttpRequest() → object",
        ])
        #expect(missing == ["WebTransport", "document.fonts"])
    }

    @Test func startingAWorkerFromABlobIsShownStepByStep() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        var calls: [String] = []
        var missing: [String] = []
        let js: JSRuntime = JSRuntime(
            frame: page.frame, missingAPIs: MissingAPILog(output: { missing.append($0) }), calls: APICallLog(output: { calls.append($0) })
        )
        js.run(script: "test", code: """
            typeof WebTransport; document.fonts;
            var address = URL.createObjectURL(new Blob(['1']));
            try { new WebTransport(address); } catch (error) {}
            document.fonts; URL.revokeObjectURL(address);
        """)
        let shown: [String] = calls.filter({ !$0.hasPrefix("(the same") })
        #expect(shown.map({ $0.replacingOccurrences(of: #""blob:[^"]*""#, with: "ADDRESS", options: .regularExpression) }) == [
            "missing WebTransport", "missing document.fonts", "new Blob(Array(1)) → object", "URL.createObjectURL(object) → ADDRESS",
            "missing WebTransport", "missing document.fonts", "URL.revokeObjectURL(ADDRESS) → undefined",
        ])
        #expect(missing == ["WebTransport", "document.fonts"])
    }

    @Test func pagesAreNotLoggedByDefault() {
        #expect(!APICallLog.isEnabled)
    }

    private func lines(_ code: String) -> [String] {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"p\">text</p>", rules: "")
        page.frame.setURL(WebURL("https://example.com/"))
        var found: [String] = []
        let js: JSRuntime = JSRuntime(frame: page.frame, calls: APICallLog(output: { found.append($0) }))
        js.run(script: "test", code: code)
        return found
    }
}
