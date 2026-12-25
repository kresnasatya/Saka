import Foundation

// MARK: - BlobURLStore

// File API §8.2: one store for the whole browser. A lock guards it, because addresses are parsed on
// any thread.
final class BlobURLStore: @unchecked Sendable {
    static let shared: BlobURLStore = BlobURLStore()

    private let lock: NSLock = NSLock()
    private var entries: [String: (entry: BlobURLEntry, owner: ObjectIdentifier)] = [:]

    func entry(at path: String) -> BlobURLEntry? {
        return lock.withLock({ entries[path]?.entry })
    }

    // File API §8.2 "generate a new blob URL"
    func add(_ entry: BlobURLEntry, for owner: JSRuntime) -> String {
        let path: String = "\(entry.origin.serialized)/\(UUID().uuidString.lowercased())"
        lock.withLock({ entries[path] = (entry, ObjectIdentifier(owner)) })
        return "blob:" + path
    }

    func remove(_ url: WebURL, by origin: DocumentOrigin) {
        guard let entry: BlobURLEntry = url.blobEntry, entry.origin.isSameOrigin(as: origin) else { return }
        lock.withLock({ entries[url.path] = nil })
    }

    // File API §8.3.3
    func removeAll(of owner: JSRuntime) {
        lock.withLock({ entries = entries.filter({ $0.value.owner != ObjectIdentifier(owner) }) })
    }
}
