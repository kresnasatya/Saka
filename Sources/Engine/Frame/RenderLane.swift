import Foundation

// MARK: - RenderLane

final class RenderLane: Sendable {
    private let queue: RenderQueue = RenderQueue()

    deinit { queue.close() }

    func perform(_ job: @escaping @Sendable () -> Void) {
        queue.add(job)
    }
}

// MARK: - RenderQueue

private final class RenderQueue: @unchecked Sendable {
    private static let stackSize: Int = 8 << 20

    private let condition: NSCondition = NSCondition()
    private var waiting: [@Sendable () -> Void] = []
    private var hasThread: Bool = false
    private var isClosed: Bool = false

    func add(_ job: @escaping @Sendable () -> Void) {
        condition.withLock({
            waiting.append(job)
            if !hasThread {
                hasThread = true
                startThread()
            }
            condition.signal()
        })
    }

    func close() {
        condition.withLock({
            isClosed = true
            condition.signal()
        })
    }

    private func startThread() {
        let thread: Thread = Thread(block: { [self] in
            while runNext() {}
        })
        thread.name = "Saka render"
        thread.stackSize = Self.stackSize
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    private func runNext() -> Bool {
        return autoreleasepool(invoking: { () -> Bool in
            guard let job: @Sendable () -> Void = next() else { return false }
            job()
            return true
        })
    }

    private func next() -> (@Sendable () -> Void)? {
        return condition.withLock({ () -> (@Sendable () -> Void)? in
            while waiting.isEmpty, !isClosed { condition.wait() }
            return waiting.isEmpty ? nil : waiting.removeFirst()
        })
    }
}
