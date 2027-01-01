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
            call("dispatchMessage", [.object(["data": .string(data), "ports": .numbers([])])])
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
        let scope: ScriptScope = ScriptScope(source: RuntimeScripts.workerSource)
        ScriptBasicsBridge().register(on: scope)
        WorkerTimers(call: { [weak self] (name: String, handle: Int) -> Void in
            guard let self, !thread.hasStopped else { return }
            call(name, [handle.scriptValue])
        }).register(on: scope)
        BlobURLBridge(page: { [weak self] in self.map({ ($0, $0.settings.origin) }) }).register(on: scope)
        ScriptRequestBridge(host: self).register(on: scope)
        CryptoBridge(host: { [weak self] in self }, isSecure: { [settings] in settings.origin.address?.isTrustworthy ?? false }).register(on: scope)
        registerWorker(on: scope)
        do {
            try engine.openScope(scope)
        } catch {
            fatalError("the runtime scripts failed to evaluate: \(error)")
        }
        if !settings.policy.allowsStringCompilation { call("guardStringCompilation") }
    }

    private func registerWorker(on functions: any ScriptFunctions) {
        functions.define("_windowID", { () -> Int in 0 })
        functions.define("_parentWindow", { (_: Int) -> Int in 0 })
        functions.define("_baseURL", { [settings] () -> String in settings.address.toString() })
        functions.define("_workerName", { [settings] () -> String in settings.name })
        functions.define("_workerOrigin", { [settings] () -> String in settings.origin.serialized })
        functions.define("_postToPage", { [output] (data: String) -> Void in output(.message(data)) })
        functions.define("_closeWorker", { [thread] () -> Void in thread.stop() })
        functions.define("__allowsStringCompilation", { [settings] () -> Bool in settings.policy.allowsStringCompilation })
        functions.define("_allowsTrustedTypePolicy", { [settings] (name: String, isTaken: Bool) -> Bool in
            settings.policy.allowsTrustedTypePolicy(name, isTaken: isTaken)
        })
        functions.define("__runTimerCode", {
            [weak self, settings] (code: String) -> Void in self?.run(code, source: settings.address.toString())
        })
        functions.define("_reportException", {
            [weak self] (_: String, message: String, stack: String?) -> Void in
            self?.report(ScriptError(message: message, stack: stack))
        })
    }

    private func run(_ code: String, source: String? = nil) {
        reportErrors({ try engine?.run(code, source: source) })
    }

    private func call(_ name: String, _ arguments: [ScriptValue] = []) {
        reportErrors({ try engine?.call(name, arguments) })
    }

    private func reportErrors(_ work: () throws -> Void) {
        do {
            try work()
        } catch let error as ScriptError {
            report(error)
        } catch {
            print("Worker", settings.address.toString(), "crashed:", error)
        }
    }

    // HTML §10.2.5: an error goes to the page only when the worker does not handle it.
    private func report(_ error: ScriptError) {
        let isHandled: Bool = (try? engine?.call("handleError", [error.scriptValue])) ?? false
        guard !isHandled else { return }
        print(ScriptErrorReport(script: settings.address.toString(), error: error).text)
        output(.error(error))
    }
}

// MARK: - Requests

extension WorkerRuntime: ScriptRequestHost {
    var requestSettings: ScriptRequestSettings? {
        return ScriptRequestSettings(
            address: settings.address, origin: settings.origin, policy: settings.policy, referrerPolicy: settings.referrerPolicy, initiator: settings.initiator,
            pageSource: settings.pageSource
        )
    }

    var resourceTimeline: JSRuntime? { nil }

    func performRequestWork(_ work: @escaping @Sendable () -> Void) {
        thread.perform(work)
    }

    func fetchRequest<Value: Sendable>(_ work: @escaping @Sendable () async -> Value, then: @escaping @Sendable (Value) -> Void) -> PageWork? {
        let page: PageWork = PageWork()
        let task: Task<Void, Never> = Task(operation: { [thread] in
            let value: Value = await work()
            thread.perform({
                guard !page.isCancelled else { return }
                then(value)
            })
        })
        page.onCancel({ task.cancel() })
        return page
    }

    func finishRequest(_ name: String, _ id: Int, _ response: [String: String]) {
        call(name, [id.scriptValue, response.scriptValue])
    }
}

// MARK: - ScriptError

extension ScriptError: ScriptResult {
    var scriptValue: ScriptValue { .object(["message": .string(message), "stack": stack.scriptValue]) }
}
