import Foundation

// MARK: - CacheResponse

struct CacheResponse {
    let status: Int
    let headers: [String: String]
    let body: Data

    var size: Int {
        return headers.reduce(body.count, { $0 + $1.key.utf8.count + $1.value.utf8.count })
    }
}

// MARK: - CacheEntry

private struct CacheEntry {
    let response: CacheResponse
    let end: Date
    let size: Int
    var lastUse: Int
}

// MARK: - ResponseCache

actor ResponseCache {
    static let shared: ResponseCache = ResponseCache(budget: .memory)

    private(set) var size: Int = 0
    private var storage: [CacheKey: CacheEntry] = [:]
    private var budget: CacheBudget
    private var useCount: Int = 0

    init(budget: CacheBudget) {
        self.budget = budget
    }

    func get(_ key: CacheKey, now: Date = Date()) -> CacheResponse? {
        guard let entry: CacheEntry = storage[key] else { return nil }
        guard entry.end > now else {
            remove(key)
            return nil
        }
        useCount += 1
        storage[key]?.lastUse = useCount
        return entry.response
    }

    // RFC 9111 §4: the newest answer replaces the old one, also when it has no lifetime and cannot be kept.
    func update(_ key: CacheKey, with response: CacheResponse, until end: Date?, now: Date = Date()) {
        remove(key)
        let entrySize: Int = response.size + key.address.utf8.count
        guard let end: Date, end > now, entrySize <= budget.largestAnswer else { return }
        useCount += 1
        storage[key] = CacheEntry(response: response, end: end, size: entrySize, lastUse: useCount)
        size += entrySize
        if size > budget.total { evict(downTo: budget.afterEviction, now: now) }
    }

    func adapt(to pressure: MemoryPressure, now: Date = Date()) {
        budget.pressure = pressure
        if pressure == .critical {
            storage = [:]
            size = 0
        } else if size > budget.total {
            evict(downTo: budget.total, now: now)
        }
    }

    // MARK: - Making room

    private func evict(downTo limit: Int, now: Date) {
        let oldestFirst: [(key: CacheKey, value: CacheEntry)] = storage.sorted(by: { $0.value.lastUse < $1.value.lastUse })
        for (key, _) in oldestFirst.filter({ $0.value.end <= now }) { remove(key) }
        for (key, _) in oldestFirst {
            guard size > limit else { return }
            remove(key)
        }
    }

    private func remove(_ key: CacheKey) {
        guard let entry: CacheEntry = storage.removeValue(forKey: key) else { return }
        size -= entry.size
    }
}
