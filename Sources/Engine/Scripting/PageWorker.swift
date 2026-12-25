import Foundation

// MARK: - PageWorker

@MainActor
final class PageWorker {
    enum State {
        case loading(waiting: [String])
        case running(WorkerRuntime)
        case terminated
    }

    let id: Int
    private(set) weak var owner: JSRuntime?
    private(set) var state: State = .loading(waiting: [])

    init(id: Int, owner: JSRuntime) {
        self.id = id
        self.owner = owner
    }

    func run(_ code: String, _ settings: WorkerSettings, atEnd end: @escaping @MainActor () -> Void) {
        guard case .loading(let waiting) = state else { return }
        let runtime: WorkerRuntime = WorkerRuntime(settings: settings, output: { [weak self] (output: WorkerOutput) -> Void in
            DispatchQueue.main.async(execute: {
                MainActor.assumeIsolated({
                    self?.receive(output)
                    if case .ended = output { end() }
                })
            })
        })
        state = .running(runtime)
        runtime.start(code)
        for data: String in waiting { runtime.post(data) }
    }

    func post(_ data: String) {
        switch state {
        case .loading(let waiting): state = .loading(waiting: waiting + [data])
        case .running(let runtime): runtime.post(data)
        case .terminated: break
        }
    }

    func terminate() {
        if case .running(let runtime) = state { runtime.stop() }
        state = .terminated
    }

    func fail() {
        dispatch("failed", .undefined)
    }

    private func receive(_ output: WorkerOutput) {
        switch output {
        case .message(let data): dispatch("message", .string(data))
        case .error(let error): dispatch("error", error.scriptValue)
        case .ended: dispatch("ended", .undefined)
        }
    }

    private func dispatch(_ event: String, _ value: ScriptValue) {
        owner?.schedule("workerMessage", { [self] in
            if case .terminated = state { return }
            owner?.dispatchWorker(event, value, to: id)
        })
    }
}
