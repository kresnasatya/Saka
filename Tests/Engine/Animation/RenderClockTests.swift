import Foundation
import Testing

@testable import Engine

private final class Ticks: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var times: [TimeInterval] = []

    func add(_ time: TimeInterval) { lock.withLock({ times.append(time) }) }
    var all: [TimeInterval] { lock.withLock({ times }) }
}

@Suite(.timeLimit(.minutes(1)))
struct RenderClockTests {
    @Test func itTicksAtTheRateOfTheDisplayUntilItIsStopped() async throws {
        let ticks: Ticks = Ticks()
        let clock: RenderClock = RenderClock(onTick: { ticks.add($0) })
        #expect(!clock.isRunning)
        clock.start()
        clock.start()
        try await Task.sleep(for: .milliseconds(500))
        clock.stop()
        let seen: [TimeInterval] = ticks.all
        #expect(!clock.isRunning)
        #expect(seen.count > 5 && seen.count <= 32, "two timers run, or none: \(seen.count)")
        #expect(seen == seen.sorted())

        try await Task.sleep(for: .milliseconds(100))
        #expect(ticks.all.count <= seen.count + 1)
    }

    @Test func aClockThatIsGoneStopsTicking() async throws {
        let ticks: Ticks = Ticks()
        var clock: RenderClock? = RenderClock(onTick: { ticks.add($0) })
        clock?.start()
        clock = nil
        try await Task.sleep(for: .milliseconds(50))
        let seen: Int = ticks.all.count
        try await Task.sleep(for: .milliseconds(100))
        #expect(ticks.all.count == seen)
    }
}
