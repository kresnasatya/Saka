import Foundation

// MARK: - CacheEntry

private struct CacheEntry {
    let response: CacheResponse
    let end: Date
    let size: Int
    var lastUse: Int
}

// MARK: - MemoryCache

struct MemoryCache {
    private(set) var size: Int = 0
    private var storage: [CacheKey: CacheEntry] = [:]
    private var budget: CacheBudget
    private var useCount: Int = 0

    init(budget: CacheBudget) {
        self.budget = budget
    }

    mutating func get(_ key: CacheKey, now: Date) -> CacheResponse? {
        guard let entry: CacheEntry = storage[key] else { return nil }
        guard entry.end > now else {
            remove(key)
            return nil
        }
        useCount += 1
        storage[key]?.lastUse = useCount
        return entry.response
    }

    @discardableResult
    mutating func update(_ key: CacheKey, with response: CacheResponse, until end: Date?, now: Date) -> CacheStatistics.Tally {
        remove(key)
        let entrySize: Int = response.size + key.address.utf8.count
        guard let end: Date, end > now, entrySize <= budget.largestAnswer else { return CacheStatistics.Tally() }
        useCount += 1
        storage[key] = CacheEntry(response: response, end: end, size: entrySize, lastUse: useCount)
        size += entrySize
        return size > budget.total ? evict(downTo: budget.afterEviction, now: now) : CacheStatistics.Tally()
    }

    mutating func adapt(to pressure: MemoryPressure, now: Date) {
        budget.pressure = pressure
        if pressure == .critical {
            removeAll()
        } else if size > budget.total {
            evict(downTo: budget.total, now: now)
        }
    }

    mutating func removeAll() {
        storage = [:]
        size = 0
    }

    // MARK: - Making room

    @discardableResult
    private mutating func evict(downTo limit: Int, now: Date) -> CacheStatistics.Tally {
        var forRoom: CacheStatistics.Tally = CacheStatistics.Tally()
        let oldestFirst: [(key: CacheKey, value: CacheEntry)] = storage.sorted(by: { $0.value.lastUse < $1.value.lastUse })
        for (key, _) in oldestFirst.filter({ $0.value.end <= now }) { remove(key) }
        for (key, entry) in oldestFirst where entry.end > now && size > limit {
            remove(key)
            forRoom += CacheStatistics.Tally(count: 1, bytes: entry.size)
        }
        return forRoom
    }

    private mutating func remove(_ key: CacheKey) {
        guard let entry: CacheEntry = storage.removeValue(forKey: key) else { return }
        size -= entry.size
    }
}
