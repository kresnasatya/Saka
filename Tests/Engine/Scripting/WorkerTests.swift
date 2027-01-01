import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct WorkerTests {
    private static let helpers: String = """
        var log = [];
        function blobWorker(code, options) {
          var address = URL.createObjectURL(new Blob([code], { type: 'text/javascript' }));
          var worker = watch(new Worker(address, options));
          URL.revokeObjectURL(address);
          return worker;
        }
        function watch(worker) {
          worker.onmessage = function (event) { log.push(event.data); };
          worker.onerror = function (event) { log.push('error ' + (event instanceof ErrorEvent ? event.message + ' ' + event.lineno : 'event')); };
          return worker;
        }

        """

    // MARK: - Starting

    @Test func aBlobWorkerAnswersEvenWhenItsAddressIsRevokedAtOnce() async throws {
        try await open { js in
            run(js, """
                var w = blobWorker("onmessage = function (e) { postMessage({ sum: e.data.a + e.data.b[0], name: name, trusted: e.isTrusted, origin: e.origin }); };", { name: 'adder' });
                w.addEventListener('message', function (e) { log.push([e.target === w, e.isTrusted, e.origin === '', e.source, e.ports.length].join()); });
                w.postMessage({ a: 1, b: [2] });
            """)
            #expect(await wait(js, for: 2))
            #expect(js.evaluate("[log[0].sum, log[0].name, log[0].trusted, log[0].origin].join() + '|' + log[1]") == "3,adder,true,|true,true,true,,0")
        }
    }

    @Test func aWorkerFromTheOwnOriginRuns() async throws {
        try await open(files: ["/w.js": "postMessage(location.href + ' ' + self.origin);"]) { js in
            run(js, "watch(new Worker('/w.js'));")
            #expect(await wait(js, for: 1))
            #expect(js.evaluate("log[0] === location.origin + '/w.js ' + location.origin") == true)
        }
    }

    @Test func thePageGoesOnWhileAWorkerIsBusy() async throws {
        try await open { js in
            run(js, """
                var w = blobWorker("var end = performance.now() + 150; while (performance.now() < end) {} postMessage('worker');");
                setTimeout(function () { log.push('page'); }, 20);
            """)
            #expect(await wait(js, for: 2))
            #expect(js.evaluate("log.join()") == "page,worker")
        }
    }

    @Test func bytesAndBlobsArrive() async throws {
        try await open { js in
            run(js, """
                var w = blobWorker("onmessage = function (e) { e.data.blob.text().then(function (t) { var b = new Uint8Array([7, 8]); postMessage([t, e.data.bytes, b], [b.buffer]); }); };");
                var bytes = new Uint8Array([1, 2]); w.postMessage({ blob: new Blob(['hi']), bytes: bytes }, [bytes.buffer]);
            """)
            #expect(await wait(js, for: 1))
            #expect(js.evaluate("log[0][0] + '|' + log[0][1].join() + '|' + log[0][2].join() + '|' + (bytes.length === (ArrayBuffer.prototype.transfer ? 0 : 2))") == "hi|1,2|7,8|true")
        }
    }

    // MARK: - Refusing

    @Test(arguments: [
        ("new Worker()", "TypeError"), ("Worker('/w.js')", "TypeError"), ("new Worker('nonsense://x')", "SyntaxError"), ("new Worker('/w.js', { type: 'x' })", "TypeError"),
        ("new Worker('/w.js', { type: 'module' })", "NotSupportedError"), ("blobWorker('').postMessage()", "TypeError"),
        ("blobWorker('').postMessage(function () {})", "DataCloneError"), ("Worker.prototype.postMessage.call({}, 1)", "TypeError"),
        ("var c = new MessageChannel(); blobWorker('').postMessage(1, [c.port1])", "NotSupportedError"), ("structuredClone(blobWorker(''))", "DataCloneError"),
    ])
    func refuses(code: String, expected: String) async throws {
        try await open { js in
            #expect(js.evaluate("nameOf(function () { \(code); })") == expected)
        }
    }

    @Test(arguments: [
        "/missing.js", "https://other-site.example/w.js", "/page.css", "data:text/javascript,postMessage(1)", "blob:https://other-site.example/x",
    ])
    func aScriptThatCannotBeUsedIsAnErrorEvent(address: String) async throws {
        try await open(files: ["/page.css": "postMessage(1)"]) { js in
            run(js, "watch(new Worker('\(address)'));")
            #expect(await wait(js, for: 1))
            #expect(js.evaluate("log.join()") == "error event")
        }
    }

    @Test func aRedirectToAnotherOriginIsAnErrorEvent() async throws {
        let other: LocalPageServer = try LocalPageServer(reply: .answer(status: 200, headers: ["Content-Type": "text/javascript"], body: "postMessage('ran');"))
        defer { other.stop() }
        let target: String = try await other.start()
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>x</p>"))
        defer { server.stop() }
        try await ServedPage.open(server) { tab in
            let js: JSRuntime = tab.rootFrame.js
            run(js, Self.helpers)
            server.setReply(.answer(status: 200, headers: ["Content-Type": "text/javascript"], body: "postMessage('own');"))
            run(js, "watch(new Worker('/own.js'));")
            #expect(await wait(js, for: 1))
            server.setReply(.answer(status: 302, headers: ["Location": target], body: ""))
            run(js, "watch(new Worker('/w.js'));")
            #expect(await wait(js, for: 2))
            #expect(js.evaluate("log.join()") == "own,error event")
        }
    }

    @Test func manyMessagesKeepTheirOrder() async throws {
        try await open { js in
            run(js, "var w = blobWorker(\"onmessage = function (e) { postMessage(e.data); };\"); for (var i = 0; i < 500; i++) w.postMessage(i);")
            #expect(await wait(js, for: 500))
            #expect(js.evaluate("log.every(function (value, index) { return value === index; })") == true)
        }
    }

    @Test(arguments: [
        ("worker-src blob:", "ran", "error event"), ("worker-src 'self'", "error event", "ran"), ("child-src 'none'; script-src 'unsafe-inline' blob:", "error event", "error event"),
        ("script-src 'unsafe-inline' blob:", "ran", "error event"), ("default-src 'none'; script-src 'unsafe-inline' 'self'", "error event", "ran"),
    ])
    func thePolicyDecidesWhichWorkersStart(policy: String, blob: String, own: String) async throws {
        try await open(files: ["/w.js": "postMessage('ran');"], policy: policy) { js in
            run(js, "blobWorker(\"postMessage('ran');\");")
            #expect(await wait(js, for: 1))
            run(js, "watch(new Worker('/w.js'));")
            #expect(await wait(js, for: 2))
            #expect(js.evaluate("log.join('|')") == "\(blob)|\(own)")
        }
    }

    @Test func aBlobWorkerHasThePolicyOfThePage() async throws {
        let code: String = "try { eval('1'); postMessage('eval'); } catch (error) { postMessage(error.name); }"
        try await open(files: ["/w.js": code], policy: "script-src 'unsafe-inline' 'self' blob:") { js in
            run(js, "blobWorker(\"\(code)\");")
            #expect(await wait(js, for: 1))
            run(js, "watch(new Worker('/w.js'));")
            #expect(await wait(js, for: 2))
            #expect(js.evaluate("log.join()") == "EvalError,eval")
        }
    }

    @Test func onlySoManyWorkersRunAtOnce() async throws {
        try await open { js in
            run(js, "var all = []; for (var i = 0; i < 17; i++) all.push(blobWorker(\"postMessage('ran');\"));")
            #expect(await wait(js, for: 17))
            #expect(js.evaluate("log.filter(function (x) { return x === 'ran'; }).length") == 16)
            run(js, "all.forEach(function (w) { w.terminate(); });")
            #expect(await ScriptedSite.wait({ js.workers.count(of: js) == 0 }))
            run(js, "log = []; blobWorker(\"postMessage('again');\");")
            #expect(await wait(js, for: 1))
            #expect(js.evaluate("log[0]") == "again")
        }
    }

    // MARK: - Errors

    @Test func anErrorInTheWorkerReachesThePageAndTheWorkerGoesOn() async throws {
        try await open { js in
            run(js, "var w = blobWorker(\"onmessage = function () { postMessage('alive'); };\\nthrow new Error('expected by WorkerTests');\"); w.postMessage(1);")
            #expect(await wait(js, for: 2))
            #expect(js.evaluate("log.join('|')") == "error Error: expected by WorkerTests 2|alive")
        }
    }

    // MARK: - Ending

    @Test func terminateSilencesABusyWorker() async throws {
        try await open { js in
            run(js, """
                var w = blobWorker("postMessage('first'); var end = performance.now() + 100; while (performance.now() < end) {} postMessage('late');");
                w.addEventListener('message', function () { w.terminate(); w.terminate(); w.postMessage(1); });
            """)
            #expect(await wait(js, for: 1))
            #expect(await ScriptedSite.wait({ js.workers.count(of: js) == 0 }))
            try await Task.sleep(nanoseconds: 30_000_000)
            #expect(js.evaluate("log.join()") == "first")
        }
    }

    @Test func terminateBeforeTheScriptArrivedRunsNothing() async throws {
        try await open(files: ["/w.js": "postMessage('ran');"]) { js in
            run(js, "var w = watch(new Worker('/w.js')); w.terminate();")
            try await Task.sleep(nanoseconds: 60_000_000)
            #expect(js.evaluate("log.length") == 0)
            #expect(js.workers.count(of: js) == 0)
        }
    }

    @Test func closeInsideTheWorkerStillDeliversWhatItSent() async throws {
        try await open { js in
            run(js, "var w = blobWorker(\"postMessage('last'); close(); setTimeout(function () { postMessage('late'); }, 0);\");")
            #expect(await wait(js, for: 1))
            #expect(await ScriptedSite.wait({ js.workers.count(of: js) == 0 }))
            #expect(js.evaluate("log.join()") == "last")
        }
    }

    @Test func workersEndWithTheirPage() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner, "/next": "<p>next</p>"]).open { tab in
            let old: JSRuntime = tab.rootFrame.js
            run(old, Self.helpers + "blobWorker(\"setInterval(function () { postMessage(1); }, 4);\");")
            #expect(await wait(old, for: 1))
            #expect(old.workers.count(of: old) == 1)
            tab.load(tab.url.resolve("/next"))
            #expect(await ScriptedSite.wait({ tab.rootFrame.js !== old && tab.isLoaded }))
            #expect(await ScriptedSite.wait({ old.workers.count(of: old) == 0 }))
        }
    }

    @Test func theLimitCountsWorkersOfAllTabs() async throws {
        let site: ScriptedSite = ScriptedSite(files: ["/": IframePage.inner, "/w.js": "setInterval(function () {}, 1000);"])
        try await site.open { (first: BrowserTab) in
            let second: BrowserTab = try await site.openAnotherTab(of: first)
            let total: WorkerCount = WorkerCount(limit: 2)
            let inFirst: WorkerStore = WorkerStore(total: total)
            let inSecond: WorkerStore = WorkerStore(total: total)
            let address: WebURL = first.url.resolve("/w.js")
            let firstPage: JSRuntime = first.rootFrame.js
            let secondPage: JSRuntime = second.rootFrame.js
            _ = inFirst.start(address, name: "", by: firstPage, in: first.rootFrame)
            _ = inSecond.start(address, name: "", by: secondPage, in: second.rootFrame)
            _ = inFirst.start(address, name: "", by: firstPage, in: first.rootFrame)
            #expect(inFirst.count(of: firstPage) == 1)
            #expect(inSecond.count(of: secondPage) == 1)
            inFirst.terminateAll(of: firstPage)
            inSecond.terminateAll(of: secondPage)
        }
    }

    @Test func closingATabEndsItsWorkers() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { (tab: BrowserTab) in
            let js: JSRuntime = tab.rootFrame.js
            run(js, IframePage.errorName + Self.helpers + "blobWorker(\"setInterval(function () { postMessage(1); }, 4);\");")
            #expect(await wait(js, for: 1))
            #expect(tab.workers.count(of: js) == 1)
            try #require(tab.browser).closeTab(tab)
            #expect(await ScriptedSite.wait({ tab.workers.count(of: js) == 0 }))
        }
    }

    // MARK: - Helpers

    private func run(_ js: JSRuntime, _ code: String) {
        js.run(script: "test", code: code)
    }

    private func wait(_ js: JSRuntime, for count: Int) async -> Bool {
        return await ScriptedSite.wait({ js.evaluate("log.length >= \(count)") == true })
    }

    private func open(files: [String: String] = [:], policy: String? = nil, _ check: (JSRuntime) async throws -> Void) async throws {
        let headers: [String: String] = policy.map({ ["content-security-policy": $0] }) ?? [:]
        let all: [String: String] = ["/": IframePage.inner].merging(files, uniquingKeysWith: { _, new in new })
        try await ScriptedSite(files: all, pageHeaders: headers).open { tab in
            run(tab.rootFrame.js, IframePage.errorName + Self.helpers)
            try await check(tab.rootFrame.js)
        }
    }
}
