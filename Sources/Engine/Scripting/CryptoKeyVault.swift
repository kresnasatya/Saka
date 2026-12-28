import Foundation

// MARK: - CryptoKeyVault

final class CryptoKeyVault: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var keys: [Int: StoredKey] = [:]
    private var last: Int = 0

    var count: Int { lock.withLock({ keys.count }) }

    func keep(_ key: StoredKey) -> Int {
        return lock.withLock({
            last += 1
            keys[last] = key
            return last
        })
    }

    func key(_ id: Int) -> StoredKey? {
        return lock.withLock({ keys[id] })
    }

    func forget(_ id: Int) {
        lock.withLock({ keys[id] = nil })
    }
}

// MARK: - StoredKey

struct StoredKey: Sendable {
    let bytes: Data
    let isExtractable: Bool
}
