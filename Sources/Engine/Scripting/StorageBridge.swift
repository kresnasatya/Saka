// MARK: - StorageBridge

final class StorageBridge {
    private let engine: any ScriptEngine
    private let page: @MainActor () -> WebURL?
    private let announce: @MainActor (StorageChange) -> Void

    init(
        engine: any ScriptEngine,
        page: @escaping @MainActor () -> WebURL?,
        announce: @escaping @MainActor (StorageChange) -> Void
    ) {
        self.engine = engine
        self.page = page
        self.announce = announce
    }

    func register() {
        registerReads()
        registerWrites()
    }

    private func registerReads() {
        engine.define("_storageAllowed", {
            [page] () -> Bool in
            MainActor.assumeIsolated({ LocalStorage.origin(of: page()) != nil })
        })

        engine.define("_storageLength", {
            [page] () -> Int in
            MainActor.assumeIsolated({ Self.area(of: page()).count })
        })

        engine.define("_storageKey", {
            [page] (index: Int) -> String? in
            MainActor.assumeIsolated({ Self.area(of: page()).key(at: index) })
        })

        engine.define("_storageGet", {
            [page] (key: String) -> String? in
            MainActor.assumeIsolated({ Self.area(of: page())[key] })
        })
    }

    // HTML §12.2.1: a call that changes nothing sends no storage event.
    private func registerWrites() {
        engine.define("_storageSet", {
            [page, announce] (key: String, value: String) -> Bool in
            MainActor.assumeIsolated({
                guard let url: WebURL = page(), let origin: String = LocalStorage.origin(of: url) else { return false }
                let old: String? = LocalStorage.shared.area(origin)[key]
                if old == value { return true }
                guard LocalStorage.shared.update(origin, { $0.set(value, for: key) }) else { return false }
                announce(StorageChange(key: key, oldValue: old, newValue: value, url: url.toString()))
                return true
            })
        })

        engine.define("_storageRemove", {
            [page, announce] (key: String) -> Void in
            MainActor.assumeIsolated({
                guard let url: WebURL = page(), let origin: String = LocalStorage.origin(of: url),
                    LocalStorage.shared.area(origin)[key] != nil
                else { return }
                let old: String? = LocalStorage.shared.update(origin, { $0.remove(key) })
                announce(StorageChange(key: key, oldValue: old, newValue: nil, url: url.toString()))
            })
        })

        engine.define("_storageClear", {
            [page, announce] () -> Void in
            MainActor.assumeIsolated({
                guard let url: WebURL = page(), let origin: String = LocalStorage.origin(of: url),
                    LocalStorage.shared.area(origin).count > 0
                else { return }
                LocalStorage.shared.update(origin, { $0.removeAll() })
                announce(StorageChange(key: nil, oldValue: nil, newValue: nil, url: url.toString()))
            })
        })
    }

    @MainActor
    private static func area(of url: WebURL?) -> StorageArea {
        guard let origin: String = LocalStorage.origin(of: url) else { return StorageArea() }
        return LocalStorage.shared.area(origin)
    }
}
