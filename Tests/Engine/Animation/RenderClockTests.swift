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
        let (heard, hear): (AsyncStream<TimeInterval>, AsyncStream<TimeInterval>.Continuation) = AsyncStream.makeStream()
        let clock: RenderClock = RenderClock(onTick: { (time: TimeInterval) in
            ticks.add(time)
            hear.yield(time)
        })
        #expect(!clock.isRunning)
        let begun: TimeInterval = RenderClock.now
        clock.start()
        clock.start()
        var seen: [TimeInterval] = []
        for await time: TimeInterval in heard.prefix(30) { seen.append(time) }
        clock.stop()
        let count: Int = ticks.all.count
        #expect(!clock.isRunning)
        try #require(seen.count == 30, "the clock does not tick")
        #expect(seen == seen.sorted())
        #expect(seen[29] - begun > 25 * secondsPerFrame, "two timers run")
        let shortest: TimeInterval = try #require(zip(seen.dropFirst(), seen).map({ $0 - $1 }).min())
        #expect(shortest < 2 * secondsPerFrame, "the clock is too slow")

        try await Task.sleep(for: .milliseconds(100))
        #expect(ticks.all.count <= count + 1)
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
