// MARK: - RequestOrder

struct RequestOrder {
    struct Ticket: Sendable {
        let key: CacheKey
        let number: Int
        fileprivate let newestAnswer: Int
    }

    private struct Requests {
        var count: Int = 0
        var newestAnswer: Int = 0
    }

    private var lastNumber: Int = 0
    private var open: [CacheKey: Requests] = [:]

    var isEmpty: Bool { open.isEmpty }

    mutating func begin(_ key: CacheKey) -> Ticket {
        lastNumber += 1
        open[key, default: Requests()].count += 1
        return Ticket(key: key, number: lastNumber, newestAnswer: open[key]?.newestAnswer ?? 0)
    }

    mutating func finish(_ ticket: Ticket) -> Bool {
        let isNewest: Bool = (open[ticket.key]?.newestAnswer ?? 0) < ticket.number
        if isNewest { open[ticket.key]?.newestAnswer = ticket.number }
        close(ticket.key)
        return isNewest
    }

    @discardableResult
    mutating func abandon(_ ticket: Ticket) -> Bool {
        let isUnchanged: Bool = open[ticket.key]?.newestAnswer == ticket.newestAnswer
        close(ticket.key)
        return isUnchanged
    }

    mutating func outdateOpenRequests() {
        lastNumber += 1
        for key: CacheKey in open.keys { open[key]?.newestAnswer = lastNumber }
    }

    private mutating func close(_ key: CacheKey) {
        open[key]?.count -= 1
        if open[key]?.count == 0 { open[key] = nil }
    }
}
