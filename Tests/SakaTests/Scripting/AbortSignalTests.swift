import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AbortSignalTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    @Test func abortTellsTheListenersOnce() {
        #expect(result("""
            var c = new AbortController(), s = c.signal;
            s.addEventListener('abort', function (e) { log.push(e.type, e.isTrusted, e.target === s, s.aborted); }); s.onabort = function () { log.push('handler'); };
            log.push(s.aborted, s.reason === undefined, c.signal === s); s.throwIfAborted(); c.abort('why'); c.abort('again'); log.push(s.reason, nameOf(function () { s.throwIfAborted(); }));
        """) == "false,true,true,abort,true,true,true,handler,why,why")
    }

    @Test(arguments: [
        ("var c = new AbortController(); c.abort(); log.push(c.signal.reason.name)", "AbortError"), ("log.push(AbortSignal.abort().reason.name, AbortSignal.abort(5).reason)", "AbortError,5"),
        ("log.push(nameOf(function () { new AbortSignal(); }))", "TypeError"), ("log.push(nameOf(function () { AbortController(); }))", "TypeError"),
        ("log.push(nameOf(function () { AbortController.prototype.abort.call({}); }))", "TypeError"), ("log.push(nameOf(function () { AbortSignal.timeout(-1); }))", "TypeError"),
        ("log.push(nameOf(function () { AbortSignal.any([{}]); }))", "TypeError"), ("log.push(nameOf(function () { structuredClone(new AbortController()); }))", "DataCloneError"),
        ("log.push(nameOf(function () { structuredClone(AbortSignal.abort()); }))", "DataCloneError"), ("log.push(new AbortController().signal instanceof EventTarget)", "true"),
    ])
    func basics(code: String, expected: String) {
        #expect(result(code + ";") == expected)
    }

    @Test func anySignalIsEnough() {
        #expect(result("""
            var a = new AbortController(), b = new AbortController(), either = AbortSignal.any([a.signal, b.signal]), nested = AbortSignal.any([either]);
            nested.onabort = function () { log.push('nested', a.signal.aborted, either.aborted); };
            b.abort('b'); a.abort('a'); log.push(either.reason, nested.reason, AbortSignal.any([a.signal, b.signal]).reason, AbortSignal.any([]).aborted);
        """) == "nested,false,true,b,b,a,false")
    }

    @Test func aSignalRemovesAListener() {
        #expect(result("""
            var c = new AbortController(), t = new EventTarget();
            t.addEventListener('x', function () { log.push('heard'); }, { signal: c.signal });
            t.dispatchEvent(new Event('x')); c.abort(); t.dispatchEvent(new Event('x'));
            t.addEventListener('x', function () { log.push('late'); }, { signal: c.signal }); t.dispatchEvent(new Event('x'));
            log.push(nameOf(function () { t.addEventListener('x', function () {}, { signal: 1 }); }));
        """) == "heard,TypeError")
    }

    @Test func aTimeoutAborts() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var s = AbortSignal.timeout(5), early = s.aborted, got; s.onabort = function () { got = early + s.reason.name; };")
            #expect(await ScriptedSite.wait({ js.evaluate("got === 'falseTimeoutError'") == true }))
        }
    }

    private func result(_ code: String) -> String? {
        Self.js.run(script: "test", code: "var log = []; function nameOf(call) { try { call(); return 'none'; } catch (error) { return error.name || String(error); } }\n" + code)
        return Self.js.evaluate("log.join()")
    }
}
