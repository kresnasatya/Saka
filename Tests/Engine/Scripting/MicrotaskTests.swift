import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct MicrotaskTests {
    // HTML §8.8
    @Test func aMicrotaskRunsAfterTheScriptInOrderWithPromises() {
        withRuntime({ js in
            js.run(script: "test", code: """
                var log = []; setTimeout(function () { log.push('timer'); }, 0);
                queueMicrotask(function () { log.push(1, arguments.length); queueMicrotask(function () { log.push(4); }); }); Promise.resolve().then(function () { log.push(2); }); queueMicrotask(function () { log.push(3); });
                log.push('script', queueMicrotask(function () {}) === undefined);
            """)
            #expect(js.evaluate("log.join()") == "script,true,1,0,2,3,4")
        })
    }

    @Test func anErrorIsReportedAndStopsNoOther() {
        withRuntime({ js in
            js.run(script: "test", code: "var log = []; queueMicrotask(function () { throw new Error('x'); }); queueMicrotask(function () { log.push('next'); }); window.addEventListener('unhandledrejection', function () { log.push('rejection'); });")
            #expect(js.evaluate("log.join()") == "next")
        })
    }

    // Libraries such as core-js put a class of their own in the place of Promise, and that class uses queueMicrotask.
    private static let replacedPromise: String = """
        var rounds = 0, Native = Promise, nativeThen = Promise.prototype.then, log = [];
        function Own(executor) {
          var own = this; own.waiting = [];
          function settle(state) { return function (value) {
            if (own.state) return; own.state = state; own.value = value;
            if (rounds++ < 1000) queueMicrotask(function () { own.waiting.splice(0).forEach(function (run) { run(); }); });
          }; }
          var resolve = settle('done'), reject = settle('failed');
          executor(function (value) { if (value && typeof value.then === 'function') value.then(resolve, reject); else resolve(value); }, reject);
        }
        Own.prototype.then = function (onValue, onError) {
          var own = this;
          return new Own(function (resolve, reject) {
            function run() { try { var handler = own.state === 'done' ? onValue : onError; if (handler) resolve(handler(own.value)); else (own.state === 'done' ? resolve : reject)(own.value); } catch (error) { reject(error); } }
            if (own.state) queueMicrotask(run); else own.waiting.push(run);
          });
        };
        Promise.prototype.then = function (onValue, onError) { var native = this; return new Own(function (resolve, reject) { nativeThen.call(native, resolve, reject); }).then(onValue, onError); };
        delete Promise.prototype.constructor; Object.setPrototypeOf(Promise.prototype, Own.prototype); Own[Symbol.species] = Own; window.Promise = Own;
        """

    @Test(arguments: [
        ("queueMicrotask(function () { log.push('ran'); });", "ran"), ("new Response('text').text().then(function (text) { log.push(text); });", "text"),
        ("new Response(new ReadableStream({ start: function (c) { c.enqueue(new Uint8Array([65])); c.close(); } })).text().then(function (text) { log.push(text); });", "A"),
        ("new ReadableStream({ start: function (c) { c.enqueue('a'); c.close(); } }).pipeTo(new WritableStream({ write: function (chunk) { log.push(chunk); } })).then(function () { log.push('end'); });", "a,end"),
        ("new MutationObserver(function (list) { log.push(list.length); }).observe(document.body, { attributes: true }); document.body.title = 'x';", "1"),
        ("new Blob(['b']).text().then(function (text) { log.push(text); });", "b"),
    ])
    func aPageCanReplacePromise(code: String, expected: String) async {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "replace", code: Self.replacedPromise)
        js.run(script: "test", code: code)
        #expect(await ScriptedSite.wait({ js.evaluate("log.join()") == expected }))
        let rounds: Int? = js.evaluate("rounds")
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(js.evaluate("rounds") == rounds)
        #expect(js.evaluate("rounds < 500") == true)
    }

    @Test(arguments: ["queueMicrotask()", "queueMicrotask(null)", "queueMicrotask('log')", "queueMicrotask({})"])
    func onlyAFunctionCanBeQueued(code: String) {
        withRuntime({ js in #expect(js.evaluate("(function () { try { \(code); } catch (error) { return error.name; } return 'none'; })()") == "TypeError") })
    }

    @Test func aWorkerHasMicrotasksToo() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>x</p>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var got, w = new Worker(URL.createObjectURL(new Blob([\"var log = []; queueMicrotask(function () { log.push(2); postMessage(log.join()); }); log.push(1);\"]))); w.onmessage = function (e) { got = e.data; };")
            #expect(await ScriptedSite.wait({ js.evaluate("got !== undefined") == true }))
            #expect(js.evaluate("got") == "1,2")
        }
    }

    private func withRuntime(_ check: (JSRuntime) -> Void) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        withExtendedLifetime(page, { check(JSRuntime(frame: page.frame)) })
    }
}
