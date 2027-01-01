import Foundation

// MARK: - TabSequence

final class TabSequence: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var last: UInt64 = 0

    func next() -> UInt64 {
        return lock.withLock({
            last += 1
            return last
        })
    }
}
