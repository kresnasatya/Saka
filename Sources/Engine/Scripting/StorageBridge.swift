// MARK: - StorageBridge

final class StorageBridge {
    private typealias Access = (store: any StorageStore, origin: String, url: WebURL)

    private let functions: any ScriptFunctions
    private let frame: @MainActor () -> Frame?
    private let announce: @MainActor (StorageChange, StorageKind) -> Void

    init(
        functions: any ScriptFunctions,
        frame: @escaping @MainActor () -> Frame?,
        announce: @escaping @MainActor (StorageChange, StorageKind) -> Void
    ) {
        self.functions = functions
        self.frame = frame
        self.announce = announce
    }

    func register() {
        registerReads()
        registerWrites()
    }

    private func registerReads() {
        functions.define("_storageAllowed", {
            [frame] (kind: String) -> Bool in
            MainActor.assumeIsolated({ Self.access(kind, frame()) != nil })
        })

        functions.define("_storageLength", {
            [frame] (kind: String) -> Int in
            MainActor.assumeIsolated({ Self.area(kind, frame()).count })
        })

        functions.define("_storageKey", {
            [frame] (kind: String, index: Int) -> String? in
            MainActor.assumeIsolated({ Self.area(kind, frame()).key(at: index) })
        })

        functions.define("_storageGet", {
            [frame] (kind: String, key: String) -> String? in
            MainActor.assumeIsolated({ Self.area(kind, frame())[key] })
        })
    }

    // HTML §12.2.1: a call that changes nothing sends no storage event.
    private func registerWrites() {
        functions.define("_storageSet", {
            [frame, announce] (name: String, key: String, value: String) -> Bool in
            MainActor.assumeIsolated({
                guard let kind: StorageKind = StorageKind(rawValue: name), let access: Access = Self.access(name, frame()) else { return false }
                let old: String? = access.store.area(access.origin)[key]
                if old == value { return true }
                guard access.store.update(access.origin, { $0.set(value, for: key) }) else { return false }
                announce(StorageChange(key: key, oldValue: old, newValue: value, url: access.url.toString()), kind)
                return true
            })
        })

        functions.define("_storageRemove", {
            [frame, announce] (name: String, key: String) -> Void in
            MainActor.assumeIsolated({
                guard let kind: StorageKind = StorageKind(rawValue: name), let access: Access = Self.access(name, frame()),
                    access.store.area(access.origin)[key] != nil
                else { return }
                let old: String? = access.store.update(access.origin, { $0.remove(key) })
                announce(StorageChange(key: key, oldValue: old, newValue: nil, url: access.url.toString()), kind)
            })
        })

        functions.define("_storageClear", {
            [frame, announce] (name: String) -> Void in
            MainActor.assumeIsolated({
                guard let kind: StorageKind = StorageKind(rawValue: name), let access: Access = Self.access(name, frame()),
                    access.store.area(access.origin).count > 0
                else { return }
                access.store.update(access.origin, { $0.removeAll() })
                announce(StorageChange(key: nil, oldValue: nil, newValue: nil, url: access.url.toString()), kind)
            })
        })
    }

    // MARK: - Finding the store

    @MainActor
    private static func access(_ name: String, _ frame: Frame?) -> Access? {
        guard let kind: StorageKind = StorageKind(rawValue: name), let frame: Frame, let url: WebURL = frame.origin.address,
            let origin: String = LocalStorage.origin(of: url)
        else { return nil }
        switch kind {
        case .local: return (LocalStorage.shared, origin, url)
        case .session: return frame.tab.map({ ($0.sessionStorage, origin, url) })
        }
    }

    @MainActor
    private static func area(_ name: String, _ frame: Frame?) -> StorageArea {
        guard let access: Access = access(name, frame) else { return StorageArea() }
        return access.store.area(access.origin)
    }
}
