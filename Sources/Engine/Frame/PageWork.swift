import Foundation

// MARK: - PageWork

final class PageWork: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var cancelled: Bool = false
    private var stop: (@Sendable () -> Void)? = nil

    var isCancelled: Bool { lock.withLock({ cancelled }) }

    func onCancel(_ stop: @escaping @Sendable () -> Void) {
        let isCancelled: Bool = lock.withLock({
            self.stop = stop
            return cancelled
        })
        if isCancelled { stop() }
    }

    func cancel() {
        let stop: (@Sendable () -> Void)? = lock.withLock({
            cancelled = true
            return self.stop
        })
        stop?()
    }
}
