// MARK: - StorageListeners

@MainActor
final class StorageListeners {
    static let shared: StorageListeners = StorageListeners()

    private var pages: [Page] = []

    private struct Page {
        weak var runtime: JSRuntime?
    }

    func add(_ runtime: JSRuntime) {
        pages.removeAll(where: { $0.runtime == nil })
        pages.append(Page(runtime: runtime))
    }

    // HTML §12.2.1 "broadcast": every other page of the same origin gets a storage event, in
    // a later task.
    func broadcast(_ change: StorageChange, from sender: JSRuntime) {
        guard let origin: String = sender.storageOrigin else { return }
        for page in pages {
            guard let runtime: JSRuntime = page.runtime, runtime !== sender, runtime.storageOrigin == origin else { continue }
            Task { @MainActor [weak runtime] in runtime?.dispatchStorage(change) }
        }
    }
}
