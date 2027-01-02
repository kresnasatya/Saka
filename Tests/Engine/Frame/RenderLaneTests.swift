import Foundation
import Testing

@testable import Engine

private final class Notes: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var numbers: [Int] = []

    func add(_ number: Int) { lock.withLock({ numbers.append(number) }) }
    var all: [Int] { lock.withLock({ numbers }) }
}

@Suite(.timeLimit(.minutes(1)))
struct RenderLaneTests {
    @Test func jobsRunInTheirOrderAwayFromTheMainThread() {
        let lane: RenderLane = RenderLane()
        let notes: Notes = Notes()
        let done: DispatchSemaphore = DispatchSemaphore(value: 0)
        for number: Int in 0..<100 { lane.perform({ notes.add(Thread.isMainThread ? -1 : number) }) }
        lane.perform({ done.signal() })

        #expect(done.wait(timeout: .now() + 10) == .success)
        #expect(notes.all == Array(0..<100))
    }

    @Test func jobsThatWaitStillRunAfterTheLaneIsGone() {
        let notes: Notes = Notes()
        let hold: DispatchSemaphore = DispatchSemaphore(value: 0)
        let done: DispatchSemaphore = DispatchSemaphore(value: 0)
        var lane: RenderLane? = RenderLane()
        lane?.perform({ hold.wait() })
        lane?.perform({ notes.add(1); done.signal() })
        lane = nil
        hold.signal()

        #expect(done.wait(timeout: .now() + 10) == .success)
        #expect(notes.all == [1])
    }

    @Test func aLaneWorksAgainAfterAPause() async throws {
        let lane: RenderLane = RenderLane()
        #expect(Self.runsAJob(lane))
        try await Task.sleep(for: .milliseconds(10))
        #expect(Self.runsAJob(lane))
    }

    @Test func whatAJobHoldsIsFreedWhenItEnds() {
        let lane: RenderLane = RenderLane()
        let done: DispatchSemaphore = DispatchSemaphore(value: 0)
        weak var held: Notes?
        do {
            let notes: Notes = Notes()
            held = notes
            lane.perform({ notes.add(1) })
        }
        lane.perform({ done.signal() })

        #expect(done.wait(timeout: .now() + 10) == .success)
        #expect(held == nil)
    }

    // MARK: - Helpers

    private static func runsAJob(_ lane: RenderLane) -> Bool {
        let done: DispatchSemaphore = DispatchSemaphore(value: 0)
        lane.perform({ done.signal() })
        return done.wait(timeout: .now() + 10) == .success
    }
}
