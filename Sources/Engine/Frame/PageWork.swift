import Foundation

// MARK: - PageWork

final class PageWork: @unchecked Sendable {
    private enum State {
        case running
        case cancelled
        case ended
    }

    private let lock: NSLock = NSLock()
    private var state: State = .running
    private var stop: (@Sendable () -> Void)? = nil
    private var ending: (@Sendable () -> Void)? = nil

    var isCancelled: Bool { lock.withLock({ state == .cancelled }) }

    func onCancel(_ stop: @escaping @Sendable () -> Void) {
        let isCancelled: Bool = lock.withLock({
            self.stop = stop
            return state == .cancelled
        })
        if isCancelled { stop() }
    }

    func whenEnded(_ ending: @escaping @Sendable () -> Void) {
        let hasEnded: Bool = lock.withLock({
            self.ending = ending
            return state != .running
        })
        if hasEnded { ending() }
    }

    func complete() {
        end(to: .ended, stopping: false)
    }

    func cancel() {
        end(to: .cancelled, stopping: true)
    }

    private func end(to newState: State, stopping: Bool) {
        let (stop, ending): ((@Sendable () -> Void)?, (@Sendable () -> Void)?) = lock.withLock({
            guard state == .running else { return (nil, nil) }
            state = newState
            return (stopping ? self.stop : nil, self.ending)
        })
        stop?()
        ending?()
    }
}
