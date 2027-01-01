import Foundation

// MARK: - WorkerCount

final class WorkerCount: @unchecked Sendable {
    static let shared: WorkerCount = WorkerCount(limit: 64)

    private let limit: Int
    private let lock: NSLock = NSLock()
    private var running: Int = 0

    init(limit: Int) {
        self.limit = limit
    }

    func reserve() -> Bool {
        return lock.withLock({
            guard running < limit else { return false }
            running += 1
            return true
        })
    }

    func release(_ count: Int = 1) {
        lock.withLock({ running -= count })
    }
}
