import Testing

@testable import Engine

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
