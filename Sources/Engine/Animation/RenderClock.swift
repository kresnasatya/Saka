import Foundation

// MARK: - RenderClock

final class RenderClock: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private let queue: DispatchQueue = DispatchQueue(label: "browser.clock", qos: .userInteractive)
    private let onTick: @Sendable (TimeInterval) -> Void
    private var timer: DispatchSourceTimer?

    init(onTick: @escaping @Sendable (TimeInterval) -> Void) {
        self.onTick = onTick
    }

    deinit { timer?.cancel() }

    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    var isRunning: Bool { lock.withLock({ timer != nil }) }

    func start() {
        lock.withLock({
            guard timer == nil else { return }
            let started: DispatchSourceTimer = DispatchSource.makeTimerSource(queue: queue)
            started.schedule(deadline: .now() + secondsPerFrame, repeating: secondsPerFrame, leeway: .milliseconds(1))
            started.setEventHandler(handler: { [onTick] in onTick(RenderClock.now) })
            started.resume()
            timer = started
        })
    }

    func stop() {
        lock.withLock({
            timer?.cancel()
            timer = nil
        })
    }
}
