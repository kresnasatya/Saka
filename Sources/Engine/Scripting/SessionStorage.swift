// MARK: - SessionStorage

// HTML §12.2.2: each tab has its own session storage, separate for every origin.
final class SessionStorage: StorageStore {
    private var areas: [String: StorageArea] = [:]

    func read<T>(_ origin: String, _ body: (StorageArea) -> T) -> T {
        return body(areas[origin] ?? StorageArea())
    }

    func update<T>(_ origin: String, _ body: (inout StorageArea) -> T) -> T {
        return body(&areas[origin, default: StorageArea()])
    }
}
