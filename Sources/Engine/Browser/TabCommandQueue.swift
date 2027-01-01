import Foundation

// MARK: - TabCommandQueue

// One queue for each tab, one reader. Commands leave in the order they came, except that of the
// resizes that wait only the newest counts, and so of the moves of the pointer with nothing between.
final class TabCommandQueue: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var waiting: [TabCommand] = []

    func push(_ command: TabCommand) {
        lock.withLock({
            if command.isResize { waiting.removeAll(where: { $0.isResize }) }
            if command.isPointerMove { while let last: TabCommand = waiting.last, last.isSamePointerMove(as: command) { waiting.removeLast() } }
            waiting.append(command)
        })
    }

    func drain() -> [TabCommand] {
        return lock.withLock({
            let all: [TabCommand] = waiting
            waiting.removeAll()
            return all
        })
    }
}
