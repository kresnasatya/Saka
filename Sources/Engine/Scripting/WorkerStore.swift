// MARK: - WorkerStore

@MainActor
final class WorkerStore {
    private static let limitPerPage: Int = 16

    private let total: WorkerCount
    private var workers: [Int: PageWorker] = [:]
    private var lastID: Int = 0

    init(total: WorkerCount = WorkerCount.shared) {
        self.total = total
    }

    deinit {
        total.release(workers.count)
    }

    func count(of owner: JSRuntime) -> Int {
        return workers.values.count(where: { $0.owner === owner })
    }

    func start(_ address: WebURL, name: String, by owner: JSRuntime, in frame: Frame) -> Int {
        removeAbandoned()
        lastID += 1
        let worker: PageWorker = PageWorker(id: lastID, owner: owner, host: frame.tab)
        guard isAllowed(address, in: frame), count(of: owner) < Self.limitPerPage, total.reserve() else {
            print("Blocked worker", address.toString())
            worker.fail()
            return worker.id
        }
        workers[worker.id] = worker
        let settings: WorkerSettings = WorkerSettings(
            address: address, name: name, origin: frame.origin, policy: frame.securityPolicy, referrerPolicy: frame.referrerPolicy, initiator: frame.initiator,
            pageSource: frame.tab?.services.pageSource
        )
        load(WorkerRequest(settings: settings, referrer: frame.effectiveReferrer(for: address)), into: worker)
        return worker.id
    }

    func post(_ data: String, to id: Int, by owner: JSRuntime) {
        worker(id, of: owner)?.post(data)
    }

    func terminate(_ id: Int, by owner: JSRuntime) {
        worker(id, of: owner).map({ end($0) })
    }

    func terminateAll(of owner: JSRuntime) {
        for worker: PageWorker in workers.values where worker.owner === owner { end(worker) }
    }

    func removeAbandoned() {
        for worker: PageWorker in workers.values where worker.owner == nil { end(worker) }
    }

    // HTML §10.2.6.3: any address of the page's origin can be used, also a blob. The frame checks who
    // made the blob.
    private func isAllowed(_ address: WebURL, in frame: Frame) -> Bool {
        let isOwn: Bool = address.blobEntry != nil || frame.origin.isOrigin(of: address)
        return isOwn && frame.allowedRequest(address, for: .worker)
    }

    private func load(_ request: WorkerRequest, into worker: PageWorker) {
        typealias Loaded = (settings: WorkerSettings, code: String)
        _ = worker.host?.fetch({ () async -> (timer: ResourceTimer?, loaded: Loaded?) in
            let timer: ResourceTimer? = ResourceTimer.make(for: request.settings.address, initiator: "script")
            return (timer, try? await request.load(timer: timer))
        }, then: { [weak self] (answer: (timer: ResourceTimer?, loaded: Loaded?)) -> Void in
            if let timer: ResourceTimer = answer.timer { worker.owner?.addResource(timer.finish(for: request.settings.origin)) }
            guard case .loading = worker.state else { return }
            guard let loaded: Loaded = answer.loaded else {
                print("Could not load worker", request.settings.address.toString())
                self?.remove(worker.id)
                worker.fail()
                return
            }
            worker.run(loaded.code, loaded.settings, atEnd: { [weak self] in self?.remove(worker.id) })
        })
    }

    private func worker(_ id: Int, of owner: JSRuntime) -> PageWorker? {
        return workers[id].flatMap({ $0.owner === owner ? $0 : nil })
    }

    private func remove(_ id: Int) {
        guard workers.removeValue(forKey: id) != nil else { return }
        total.release()
    }

    private func end(_ worker: PageWorker) {
        if case .loading = worker.state { remove(worker.id) }
        worker.terminate()
    }
}
