import Foundation

// MARK: - DiskCacheIndex

struct DiskCacheIndex: Sendable {
    struct Entry: Sendable {
        let size: Int
        let end: Date
        var lastUse: Date
    }

    struct Evicted {
        var names: [String]
        var forRoom: CacheStatistics.Tally = CacheStatistics.Tally()
    }

    private(set) var size: Int = 0
    private var entries: [String: Entry] = [:]

    func contains(_ name: String) -> Bool {
        return entries[name] != nil
    }

    mutating func insert(_ entry: Entry, for name: String) {
        remove(name)
        entries[name] = entry
        size += entry.size
    }

    mutating func remove(_ name: String) {
        guard let entry: Entry = entries.removeValue(forKey: name) else { return }
        size -= entry.size
    }

    mutating func use(_ name: String, at now: Date) {
        entries[name]?.lastUse = now
    }

    mutating func addMissing(from other: DiskCacheIndex, where exists: (String) -> Bool) {
        for (name, entry) in other.entries where !contains(name) && exists(name) { insert(entry, for: name) }
    }

    mutating func evict(downTo limit: Int, now: Date) -> Evicted {
        let oldestFirst: [(key: String, value: Entry)] = entries.sorted(by: { $0.value.lastUse < $1.value.lastUse })
        var evicted: Evicted = Evicted(names: oldestFirst.filter({ $0.value.end <= now }).map(\.key))
        for name: String in evicted.names { remove(name) }
        for (name, entry) in oldestFirst where entry.end > now && size > limit {
            remove(name)
            evicted.names.append(name)
            evicted.forRoom += CacheStatistics.Tally(count: 1, bytes: entry.size)
        }
        return evicted
    }
}
