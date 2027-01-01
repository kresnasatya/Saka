import Foundation

// MARK: - StandIn

final class StandIn: @unchecked Sendable {
    private let mailbox: StandInMailbox = StandInMailbox()
    private let desk: StandInDesk
    private let clock: RenderClock

    init(for tab: TabID, on lane: RenderLane) {
        let desk: StandInDesk = StandInDesk(tab: tab)
        let mailbox: StandInMailbox = self.mailbox
        self.desk = desk
        self.clock = RenderClock(onTick: { [weak lane] (time: TimeInterval) in
            guard mailbox.wantsTick(at: time) else { return }
            lane?.perform({ mailbox.work({ desk.draw(at: time, $0) }) })
        })
    }

    // MARK: - From the page

    func take(_ picture: StandInPicture, to frameLane: FrameLane) {
        mailbox.put(picture, frameLane)
        if picture.animates { clock.start() } else { clock.stop() }
    }

    func noteAnswer() {
        mailbox.noteAnswer(at: RenderClock.now)
    }

    func whilePaused<Result>(_ body: () -> Result) -> Result {
        mailbox.pause()
        defer { mailbox.resume(at: RenderClock.now) }
        return body()
    }

    func dismiss() {
        clock.stop()
        mailbox.clear()
    }

    var isWatching: Bool { clock.isRunning }
}

// MARK: - StandInMailbox

private final class StandInMailbox: @unchecked Sendable {
    private static let patience: TimeInterval = 0.04

    private let condition: NSCondition = NSCondition()
    private var order: StandInOrder?
    private var lastAnswer: TimeInterval = RenderClock.now
    private var state: (pauses: Int, isQueued: Bool, isWorking: Bool) = (0, false, false)

    func put(_ picture: StandInPicture, _ frameLane: FrameLane) {
        condition.withLock({ order = StandInOrder(picture: picture, frameLane: frameLane) })
    }

    func clear() {
        condition.withLock({ order = nil })
    }

    func noteAnswer(at time: TimeInterval) {
        condition.withLock({ lastAnswer = time })
    }

    func wantsTick(at time: TimeInterval) -> Bool {
        return condition.withLock({
            guard order != nil, state.pauses == 0, !state.isQueued, time - lastAnswer > Self.patience else { return false }
            state.isQueued = true
            return true
        })
    }

    func work(_ body: (StandInOrder) -> Void) {
        let current: StandInOrder? = condition.withLock({
            state.isQueued = false
            guard state.pauses == 0, RenderClock.now - lastAnswer > Self.patience else { return nil }
            state.isWorking = order != nil
            return order
        })
        guard let current: StandInOrder else { return }
        body(current)
        condition.withLock({
            state.isWorking = false
            condition.broadcast()
        })
    }

    func pause() {
        condition.withLock({
            state.pauses += 1
            while state.isWorking { condition.wait() }
        })
    }

    func resume(at time: TimeInterval) {
        condition.withLock({
            state.pauses -= 1
            lastAnswer = time
        })
    }
}

// MARK: - StandInOrder

final class StandInOrder: @unchecked Sendable {
    let picture: StandInPicture
    let frameLane: FrameLane

    init(picture: StandInPicture, frameLane: FrameLane) {
        self.picture = picture
        self.frameLane = frameLane
    }
}
