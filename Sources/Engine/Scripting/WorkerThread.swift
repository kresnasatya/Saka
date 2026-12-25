import Foundation

// MARK: - WorkerThread

final class WorkerThread: @unchecked Sendable {
    private static let stackSize: Int = 8 << 20

    private let lock: NSLock = NSLock()
    private var loop: CFRunLoop?
    private var waiting: [() -> Void] = []
    private var isStopped: Bool = false

    func start(atEnd end: @escaping () -> Void) {
        let thread: Thread = Thread(block: { [self] in
            RunLoop.current.add(Port(), forMode: .default)
            open(CFRunLoopGetCurrent())
            while !hasStopped {
                autoreleasepool(invoking: { _ = CFRunLoopRunInMode(.defaultMode, .greatestFiniteMagnitude, false) })
            }
            lock.withLock({ waiting = [] })
            autoreleasepool(invoking: end)
        })
        thread.name = "Saka worker"
        thread.stackSize = Self.stackSize
        thread.start()
    }

    func perform(_ work: @escaping () -> Void) {
        lock.withLock({
            guard !isStopped else { return }
            waiting.append(work)
            wake()
        })
    }

    func stop() {
        lock.withLock({
            isStopped = true
            wake()
        })
    }

    var hasStopped: Bool { lock.withLock({ isStopped }) }

    private func open(_ current: CFRunLoop) {
        lock.withLock({
            loop = current
            wake()
        })
    }

    private func wake() {
        guard let loop: CFRunLoop else { return }
        CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue, { [weak self] in self?.runNext() })
        CFRunLoopWakeUp(loop)
    }

    private func runNext() {
        while let work: () -> Void = next() { work() }
        if hasStopped { CFRunLoopStop(CFRunLoopGetCurrent()) }
    }

    private func next() -> (() -> Void)? {
        return lock.withLock({ isStopped || waiting.isEmpty ? nil : waiting.removeFirst() })
    }
}
