import Foundation

// MARK: - PageTimers

final class PageTimers: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var waiting: [PageTimer] = []
    private var lastNumber: UInt64 = 0
    private var wakeTime: DispatchTime?

    // HTML §8.6 "run steps after a timeout": timers that are due run in the order of their times, and equal ones in the order they were set.
    func add(after delay: TimeInterval, for page: PageWork, _ work: @escaping PageHost.Work) {
        let deadline: DispatchTime = .now() + max(0, delay)
        lock.withLock({
            lastNumber += 1
            let timer: PageTimer = PageTimer(time: (deadline, lastNumber), page: page, scope: .current, work: work)
            let place: Int = waiting.lastIndex(where: { $0.time < timer.time }).map({ $0 + 1 }) ?? 0
            waiting.insert(timer, at: place)
            wakeForFirst()
        })
    }

    func forget(_ page: PageWork) {
        lock.withLock({ waiting.removeAll(where: { $0.page === page }) })
    }

    private func wakeForFirst() {
        guard let first: DispatchTime = waiting.first?.time.deadline else { return }
        if let wakeTime: DispatchTime, wakeTime <= first { return }
        wakeTime = first
        DispatchQueue.main.asyncAfter(deadline: first, execute: { [weak self] in
            MainActor.assumeIsolated({ self?.runDue(at: first) })
        })
    }

    @MainActor
    private func runDue(at time: DispatchTime) {
        let last: UInt64 = lock.withLock({
            if wakeTime == time { wakeTime = nil }
            return lastNumber
        })
        let now: DispatchTime = .now()
        while let timer: PageTimer = takeDue(before: now, upTo: last) {
            guard !timer.page.isCancelled else { continue }
            timer.scope.run({ MainActor.assumeIsolated({ timer.work() }) })
            timer.page.complete()
        }
        lock.withLock({ wakeForFirst() })
    }

    private func takeDue(before now: DispatchTime, upTo last: UInt64) -> PageTimer? {
        return lock.withLock({
            guard let first: PageTimer = waiting.first, first.time.deadline <= now, first.time.number <= last else { return nil }
            return waiting.removeFirst()
        })
    }
}

// MARK: - PageTimer

private struct PageTimer {
    let time: (deadline: DispatchTime, number: UInt64)
    let page: PageWork
    let scope: HostScope
    let work: PageHost.Work
}
