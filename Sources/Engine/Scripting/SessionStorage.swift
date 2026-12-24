// MARK: - SessionStorage

// HTML §12.2.2: each tab has its own session storage, separate for every origin.
@MainActor
final class SessionStorage: StorageStore {
    private var areas: [String: StorageArea] = [:]

    func area(_ origin: String) -> StorageArea {
        return areas[origin] ?? StorageArea()
    }

    func update<T>(_ origin: String, _ body: (inout StorageArea) -> T) -> T {
        return body(&areas[origin, default: StorageArea()])
    }
}
