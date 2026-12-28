// MARK: - WorkerRuntime

// HTML §10.2.4: a worker has its own global object and event loop. Saka gives it a thread, and makes
// and frees its engine there. Only text goes in and out.
final class WorkerRuntime: @unchecked Sendable {
    private let settings: WorkerSettings
    private let output: @Sendable (WorkerOutput) -> Void
    private let thread: WorkerThread = WorkerThread()
    private var engine: (any ScriptEngine)?

    init(settings: WorkerSettings, output: @escaping @Sendable (WorkerOutput) -> Void) {
        self.settings = settings
        self.output = output
    }

    // MARK: - From the page

    func start(_ code: String, missingAPIs: MissingAPILog? = nil) {
        let log: MissingAPILog? = missingAPIs ?? MissingAPILog.ifEnabled(page: "worker " + settings.address.toString())
        thread.start(atEnd: { [self] in
            engine = nil
            BlobURLStore.shared.removeAll(of: self)
            output(.ended)
        })
        thread.perform({ [self] in
            makeEngine(watching: log?.globalWatch)
            log?.start()
            run(code, source: settings.address.toString())
        })
    }

    func post(_ data: String) {
        thread.perform({ [self] in
            engine?.setGlobal("__message", .object(["data": .string(data), "ports": .numbers([])]))
            run("__dispatchWorkerMessage(__message)")
        })
    }

    // HTML §10.2.4 "terminate a worker". A script that is running goes on to its end, because
    // JavaScriptCore has no public way to stop it.
    func stop() {
        thread.stop()
    }

    // MARK: - On the thread

    private func makeEngine(watching watch: GlobalWatch?) {
        let engine: any ScriptEngine = PlatformServices.backend.makeScriptEngine(watching: watch)
        self.engine = engine
        ScriptBasicsBridge().register(on: engine)
        WorkerTimers(run: { [weak self] (code: String) -> Void in
            guard let self, !thread.hasStopped else { return }
            run(code)
        }).register(on: engine)
        BlobURLBridge(page: { [weak self] in self.map({ ($0, $0.settings.origin) }) }).register(on: engine)
        ScriptRequestBridge(host: self).register(on: engine)
        CryptoBridge(host: { [weak self] in self }, isSecure: { [settings] in settings.origin.address?.isTrustworthy ?? false }).register(on: engine)
        registerScope(on: engine)
        for name: String in RuntimeScripts.shared + RuntimeScripts.worker {
            do {
                try engine.run(RuntimeScripts.source(of: name))
            } catch {
                fatalError("\(name).js failed to evaluate: \(error)")
            }
        }
        if !settings.policy.allowsStringCompilation { run("__guardStringCompilation()") }
    }

    private func registerScope(on engine: any ScriptEngine) {
        engine.define("_windowID", { () -> Int in 0 })
        engine.define("_parentWindow", { (_: Int) -> Int in 0 })
        engine.define("_baseURL", { [settings] () -> String in settings.address.toString() })
        engine.define("_workerName", { [settings] () -> String in settings.name })
        engine.define("_workerOrigin", { [settings] () -> String in settings.origin.serialized })
        engine.define("_postToPage", { [output] (data: String) -> Void in output(.message(data)) })
        engine.define("_closeWorker", { [thread] () -> Void in thread.stop() })
        engine.define("__allowsStringCompilation", { [settings] () -> Bool in settings.policy.allowsStringCompilation })
        engine.define("_allowsTrustedTypePolicy", { [settings] (name: String, isTaken: Bool) -> Bool in
            settings.policy.allowsTrustedTypePolicy(name, isTaken: isTaken)
        })
        engine.define("__runTimerCode", {
            [weak self, settings] (code: String) -> Void in self?.run(code, source: settings.address.toString())
        })
        engine.define("_reportException", {
            [weak self] (_: String, message: String, stack: String?) -> Void in
            self?.report(ScriptError(message: message, stack: stack))
        })
    }

    private func run(_ code: String, source: String? = nil) {
        do {
            try engine?.run(code, source: source)
        } catch let error as ScriptError {
            report(error)
        } catch {
            print("Worker", settings.address.toString(), "crashed:", error)
        }
    }

    // HTML §10.2.5: an error goes to the page only when the worker does not handle it.
    private func report(_ error: ScriptError) {
        engine?.setGlobal("__error", error.scriptValue)
        let isHandled: Bool = (try? engine?.evaluate("__handleError(__error)")) ?? false
        guard !isHandled else { return }
        print(ScriptErrorReport(script: settings.address.toString(), error: error).text)
        output(.error(error))
    }
}

// MARK: - Requests

extension WorkerRuntime: ScriptRequestHost {
    var requestSettings: ScriptRequestSettings? {
        return ScriptRequestSettings(
            address: settings.address, origin: settings.origin, policy: settings.policy, referrerPolicy: settings.referrerPolicy, initiator: settings.initiator
        )
    }

    var resourceTimeline: JSRuntime? { nil }

    func performRequestWork(_ work: @escaping @Sendable () -> Void) {
        thread.perform(work)
    }

    func finishRequest(_ callback: String, _ id: Int, _ response: [String: String]) {
        engine?.setGlobal("__response", response.scriptValue)
        run("\(callback)(\(id), __response)")
    }
}

// MARK: - ScriptError

extension ScriptError: ScriptResult {
    var scriptValue: ScriptValue { .object(["message": .string(message), "stack": stack.scriptValue]) }
}
