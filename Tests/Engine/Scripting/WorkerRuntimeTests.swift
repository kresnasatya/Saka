import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
struct WorkerRuntimeTests {
    // MARK: - What a script finds

    @Test func aScriptRunsOnItsOwnThreadWithoutAPage() async {
        let (log, worker): (Log, WorkerRuntime) = start("""
            postMessage(['document', 'window', 'parent', 'localStorage', 'history', 'Worker', 'Node', 'requestAnimationFrame'].filter(function (name) { return name in self; }).join());
            postMessage([self === globalThis, self instanceof DedicatedWorkerGlobalScope, self instanceof WorkerGlobalScope, name, location.href, String(location),
              location.origin, origin].join());
            postMessage(['setTimeout', 'atob', 'crypto', 'performance', 'URL', 'Blob', 'TextEncoder', 'structuredClone', 'console', 'Event'].filter(function (name) { return !(name in self); }).join());
        """)
        #expect(await log.wait(for: 3))
        #expect(log.messages == [
            "\"\"", "\"true,true,true,w,https://a.example/w.js,https://a.example/w.js,https://a.example,https://a.example\"", "\"\"",
        ])
        #expect(!log.wasOnMainThread)
        worker.stop()
        #expect(await log.waitForEnd())
    }

    @Test func theToolsWork() async {
        let (log, worker): (Log, WorkerRuntime) = start("""
            new Blob(['a', new TextEncoder().encode('b')]).text().then(function (text) {
              postMessage([text, atob(btoa('x')), crypto.randomUUID().length, performance.now() >= 0, new URL('/b', location.href).href, structuredClone({ a: 1 }).a].join());
            });
            try { DedicatedWorkerGlobalScope(); } catch (error) { postMessage(error.name); }
            try { new WorkerGlobalScope(); } catch (error) { postMessage(error.name); }
        """)
        #expect(await log.wait(for: 3))
        #expect(Set(log.messages) == ["\"ab,x,36,true,https://a.example/b,1\"", "\"TypeError\""])
        worker.stop()
    }

    // Geometry Interfaces 1 §6: a worker has no CSS parser.
    @Test func aWorkerCanCalculateWithMatricesAndImages() async {
        let (log, worker): (Log, WorkerRuntime) = start("""
            var name = ''; try { new DOMMatrix('scale(2)'); } catch (error) { name = error.name; }
            postMessage([new DOMMatrix().scale(2).transformPoint({ x: 3 }).x, new ImageData(2, 2).data.length, name, 'WebKitCSSMatrix' in self].join());
        """)
        #expect(await log.wait(for: 1))
        #expect(log.messages == ["\"6,16,TypeError,false\""])
        worker.stop()
    }

    // Web Cryptography Level 2 §14
    @Test func aWorkerCanEncryptAndHash() async {
        let (log, worker): (Log, WorkerRuntime) = start("""
            crypto.subtle.digest('SHA-1', new TextEncoder().encode('abc')).then(function (digest) { postMessage([isSecureContext, new Uint8Array(digest)[0]].join()); });
        """)
        #expect(await log.wait(for: 1))
        #expect(log.messages == ["\"true,169\""])
        worker.stop()
    }

    // MARK: - Messages and timers

    @Test func messagesWaitForTheScriptAndKeepTheirOrder() async {
        let log: Log = Log()
        let worker: WorkerRuntime = WorkerRuntime(settings: Self.settings(), output: { log.add($0) })
        worker.start("var seen = []; onmessage = function (event) { seen.push(event.data); if (seen.length === 3) postMessage(seen); };")
        for number: Int in 1...3 { worker.post("[\(number),[]]") }
        #expect(await log.wait(for: 1))
        #expect(log.data == [#"[["ref",0],[["List",[1,2,3]]]]"#])
        worker.stop()
    }

    @Test func brokenDataGivesAnErrorEvent() async {
        let (log, worker): (Log, WorkerRuntime) = start("onmessage = function () { postMessage('no'); }; onmessageerror = function (event) { postMessage(String(event.data)); };")
        worker.post("{")
        #expect(await log.wait(for: 1))
        #expect(log.messages == ["\"null\""])
        worker.stop()
    }

    @Test func timersRun() async {
        let (log, worker): (Log, WorkerRuntime) = start("""
            var count = 0;
            var interval = setInterval(function (step) { count += step; if (count === 3) { clearInterval(interval); postMessage('interval ' + count); } }, 4, 1);
            clearTimeout(setTimeout(function () { postMessage('cleared'); }, 1));
            setTimeout('postMessage("text " + (this === self))', 40);
        """)
        #expect(await log.wait(for: 2))
        try? await Task.sleep(nanoseconds: 30_000_000)
        #expect(log.messages == ["\"interval 3\"", "\"text true\""])
        worker.stop()
    }

    // MARK: - Errors

    @Test(arguments: [
        ("throw new RangeError('expected by WorkerRuntimeTests');", "RangeError: expected by WorkerRuntimeTests"),
        ("setTimeout(function () { throw new Error('expected by WorkerRuntimeTests'); }, 1);", "Error: expected by WorkerRuntimeTests"),
        ("addEventListener('x', function () { throw new Error('expected by WorkerRuntimeTests'); }); dispatchEvent(new Event('x'));", "Error: expected by WorkerRuntimeTests"),
        ("onerror = function () { throw new Error('second, expected by WorkerRuntimeTests'); }; throw new Error('expected by WorkerRuntimeTests');", nil),
    ] as [(String, String?)])
    func anErrorIsPassedOnAndTheWorkerGoesOn(code: String, expected: String?) async {
        let (log, worker): (Log, WorkerRuntime) = start(code)
        worker.post("[1,[]]")
        #expect(await log.waitForErrors())
        if let expected: String { #expect(log.errors.map(\.message) == [expected]) }
        #expect(log.errors.last?.stack?.contains("https://a.example/w.js") == true)
        worker.stop()
        #expect(await log.waitForEnd())
    }

    @Test func aScriptThatCannotBeReadIsAnError() async {
        let (log, worker): (Log, WorkerRuntime) = start("var = ;")
        #expect(await log.waitForErrors())
        #expect(log.errors.first?.message.hasPrefix("SyntaxError") == true)
        worker.stop()
    }

    @Test func aHandledErrorIsNotPassedOn() async {
        let (log, worker): (Log, WorkerRuntime) = start("""
            onerror = function (message, file, line, column, error) { postMessage([message, file, line, column > 0, error].join()); return true; };

            throw new Error('handled');
        """)
        #expect(await log.wait(for: 1))
        #expect(log.messages == ["\"Error: handled,https://a.example/w.js,3,true,\""])
        #expect(log.errors.isEmpty)
        worker.stop()
    }

    // MARK: - Policy

    @Test(arguments: [("script-src 'self'", "EvalError"), ("script-src 'self' 'unsafe-eval'", "2")])
    func thePolicyDecidesAboutTextAsCode(policy: String, expected: String) async {
        let (log, worker): (Log, WorkerRuntime) = start("try { postMessage(String(eval('1 + 1'))); } catch (error) { postMessage(error.name); }", policy: policy)
        #expect(await log.wait(for: 1))
        #expect(log.messages == ["\"\(expected)\""])
        worker.stop()
    }

    @Test func aTrustedScriptRunsInAWorker() async {
        let (log, worker): (Log, WorkerRuntime) = start("""
            var policy = null;
            if (self.trustedTypes) try { policy = self.trustedTypes.createPolicy('w', { createScript: function (s) { return s; } }); } catch (error) { postMessage(error.message); }
            onmessage = function (event) { postMessage([policy !== null, eval(policy ? policy.createScript(event.data) : event.data)].join()); };
        """)
        worker.post("[\"6 * 7\",[]]")
        #expect(await log.wait(for: 1))
        #expect(log.messages == ["\"true,42\""])
        worker.stop()
    }

    @Test func thePolicyDecidesAboutTrustedTypesInAWorker() async {
        let (log, worker): (Log, WorkerRuntime) = start("""
            postMessage(['a', 'b'].map(function (name) { try { trustedTypes.createPolicy(name); return 'ok'; } catch (error) { return error.name; } }).join());
        """, policy: "trusted-types a")
        #expect(await log.wait(for: 1))
        #expect(log.messages == ["\"ok,TypeError\""])
        worker.stop()
    }

    // MARK: - Missing features

    @Test func whatAWorkerLooksForInVainIsNamed() async {
        let log: Log = Log()
        let missing: Log = Log()
        let worker: WorkerRuntime = WorkerRuntime(settings: Self.settings(), output: { log.add($0) })
        worker.start("typeof WebTransport; typeof atob; typeof WebTransport; postMessage('done');", missingAPIs: MissingAPILog(output: { missing.add(.message($0)) }))
        #expect(await log.wait(for: 1))
        #expect(missing.data == ["WebTransport"])
        worker.stop()
    }

    // MARK: - The end

    @Test func closeEndsItAfterTheCurrentTask() async {
        let (log, worker): (Log, WorkerRuntime) = start("setTimeout(function () { postMessage('late'); }, 0); onmessage = function () { postMessage('late'); }; close(); postMessage('last');")
        worker.post("[1,[]]")
        #expect(await log.waitForEnd())
        #expect(log.messages == ["\"last\""])
    }

    @Test func stoppingDoesNotWaitForABusyWorker() async {
        let (log, worker): (Log, WorkerRuntime) = start("postMessage('busy'); var end = performance.now() + 200; while (performance.now() < end) {} setTimeout(function () { postMessage('late'); }, 0);")
        #expect(await log.wait(for: 1))
        let before: ContinuousClock.Instant = ContinuousClock.now
        worker.stop()
        worker.stop()
        #expect(ContinuousClock.now - before < .milliseconds(100))
        #expect(await log.waitForEnd())
        worker.post("[1,[]]")
        #expect(log.messages == ["\"busy\""])
    }

    @Test func stoppingBeforeItStartedRunsNothingMore() async {
        for _ in 0..<50 {
            let (log, worker): (Log, WorkerRuntime) = start("setInterval(function () {}, 4);")
            worker.stop()
            #expect(await log.waitForEnd())
        }
    }

    @Test func aWorkerThatEndedIsFreed() async {
        weak var gone: WorkerRuntime?
        do {
            let (log, worker): (Log, WorkerRuntime) = start("setInterval(function () {}, 4); onmessage = function () {};")
            gone = worker
            worker.stop()
            #expect(await log.waitForEnd())
        }
        #expect(await Log.wait({ gone == nil }))
    }

    // MARK: - Helpers

    private static func settings(policy: String? = nil) -> WorkerSettings {
        let address: WebURL = WebURL("https://a.example/w.js")
        return WorkerSettings(
            address: address, name: "w", origin: DocumentOrigin(address: address, owner: DocumentID(raw: 1)),
            policy: ContentSecurityPolicyList(header: policy, page: address), referrerPolicy: ReferrerPolicy(header: ""), initiator: .user,
            pageSource: nil
        )
    }

    private func start(_ code: String, policy: String? = nil) -> (Log, WorkerRuntime) {
        let log: Log = Log()
        let worker: WorkerRuntime = WorkerRuntime(settings: Self.settings(policy: policy), output: { log.add($0) })
        worker.start(code)
        return (log, worker)
    }
}

// MARK: - Log

private final class Log: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var outputs: [WorkerOutput] = []
    private var sawMainThread: Bool = false

    var wasOnMainThread: Bool { lock.withLock({ sawMainThread }) }

    var data: [String] {
        return all.compactMap({ (output: WorkerOutput) -> String? in
            guard case .message(let data) = output else { return nil }
            return data
        })
    }

    var messages: [String] {
        return data.map({ $0.hasSuffix(",[]]") ? String($0.dropFirst().dropLast(",[]]".count)) : $0 })
    }

    var errors: [ScriptError] {
        return all.compactMap({ (output: WorkerOutput) -> ScriptError? in
            guard case .error(let error) = output else { return nil }
            return error
        })
    }

    private var all: [WorkerOutput] { lock.withLock({ outputs }) }

    func add(_ output: WorkerOutput) {
        lock.withLock({
            outputs.append(output)
            sawMainThread = sawMainThread || Thread.isMainThread
        })
    }

    func wait(for count: Int) async -> Bool {
        return await Self.wait({ data.count >= count })
    }

    func waitForErrors() async -> Bool {
        return await Self.wait({ !errors.isEmpty })
    }

    func waitForEnd() async -> Bool {
        return await Self.wait({
            guard case .ended? = all.last else { return false }
            return true
        })
    }

    static func wait(_ condition: () -> Bool) async -> Bool {
        let deadline: ContinuousClock.Instant = ContinuousClock.now + .seconds(10)
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return true
    }
}
