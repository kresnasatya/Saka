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

    @Test func aLaneWorksAgainAfterAPause() {
        let lane: RenderLane = RenderLane()
        for _ in 0..<2 {
            let done: DispatchSemaphore = DispatchSemaphore(value: 0)
            lane.perform({ done.signal() })
            #expect(done.wait(timeout: .now() + 10) == .success)
            Thread.sleep(forTimeInterval: 0.01)
        }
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
}
