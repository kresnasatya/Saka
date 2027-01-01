import Foundation

// MARK: - StorageListeners

final class StorageListeners: @unchecked Sendable {
    typealias Deliver = @Sendable (StorageMessage) -> Void

    static let shared: StorageListeners = StorageListeners()

    private let lock: NSLock = NSLock()
    private var listeners: [ObjectIdentifier: Deliver] = [:]

    func add(_ document: ObjectIdentifier, _ deliver: @escaping Deliver) {
        lock.withLock({ listeners[document] = deliver })
    }

    func remove(_ document: ObjectIdentifier) {
        _ = lock.withLock({ listeners.removeValue(forKey: document) })
    }

    // HTML §12.2.1 "broadcast": every other document gets a message, and it opens a storage event
    // only if its own scope shares the storage, in a later task.
    func broadcast(_ message: StorageMessage) {
        let receivers: [Deliver] = lock.withLock({
            listeners.compactMap({ (document: ObjectIdentifier, deliver: @escaping Deliver) -> Deliver? in
                document == message.sender ? nil : deliver
            })
        })
        for deliver: Deliver in receivers { deliver(message) }
    }
}
