// MARK: - WorkerBridge

final class WorkerBridge {
    typealias Page = (owner: JSRuntime, frame: Frame)

    private let page: @MainActor () -> Page?

    init(page: @escaping @MainActor () -> Page?) {
        self.page = page
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_startWorker", {
            [page] (address: String, name: String) -> Int in
            MainActor.assumeIsolated({
                guard let (owner, frame): Page = page() else { return 0 }
                return WorkerStore.shared.start(WebURL(address), name: name, by: owner, in: frame)
            })
        })

        functions.define("_postToWorker", {
            [page] (id: Int, data: String) -> Void in
            MainActor.assumeIsolated({
                guard let (owner, _): Page = page() else { return }
                WorkerStore.shared.post(data, to: id, by: owner)
            })
        })

        functions.define("_terminateWorker", {
            [page] (id: Int) -> Void in
            MainActor.assumeIsolated({
                guard let (owner, _): Page = page() else { return }
                WorkerStore.shared.terminate(id, by: owner)
            })
        })
    }
}
