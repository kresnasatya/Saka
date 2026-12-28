import Foundation

// MARK: - CacheStatistics

struct CacheStatistics: Codable, Sendable {
    enum Event: String, CaseIterable, Sendable {
        case memoryHit
        case diskHit
        case download
        case notKept
        case removedFromMemory
        case removedFromDisk
    }

    struct Tally: Codable, Equatable, Sendable {
        var count: Int = 0
        var bytes: Int = 0

        static func += (left: inout Tally, right: Tally) {
            left.count += right.count
            left.bytes += right.bytes
        }
    }

    private(set) var since: Date
    private var tallies: [String: Tally] = [:]

    init(since: Date) {
        self.since = since
    }

    subscript(event: Event) -> Tally {
        return tallies[event.rawValue] ?? Tally()
    }

    mutating func add(_ tally: Tally, to event: Event) {
        tallies[event.rawValue, default: Tally()] += tally
    }

    mutating func continueFrom(_ earlier: CacheStatistics) {
        since = earlier.since
        for event: Event in Event.allCases { add(earlier[event], to: event) }
    }

    var counters: [String: Int] {
        var counters: [String: Int] = [:]
        for event: Event in Event.allCases {
            counters["\(event.rawValue).count"] = self[event].count
            counters["\(event.rawValue).bytes"] = self[event].bytes
        }
        return counters
    }
}
