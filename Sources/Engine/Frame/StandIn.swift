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
            lane?.perform({ mailbox.work({ mailbox.report(desk.draw(at: time, $0, $1)) }) })
        })
    }

    // MARK: - From the page

    func take(_ picture: StandInPicture, to frameLane: FrameLane) {
        if mailbox.put(picture, frameLane) { clock.start() } else { clock.stop() }
    }

    func noteAnswer() {
        if !mailbox.noteAnswer(at: RenderClock.now) { clock.stop() }
    }

    func takeReport() -> StandInReport {
        return mailbox.takeReport()
    }

    // MARK: - From the window

    func point(at position: Point?) {
        if mailbox.point(at: position) { clock.start() }
    }

    func reportCursor(to show: (@Sendable (CursorKind) -> Void)?) {
        mailbox.setCursorReport(show)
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
    private var turn: StandInTurn = StandInTurn()
    private var window: StandInWindow = StandInWindow()

    private var hasWork: Bool { order.map({ $0.picture.animates || window.pointer != nil }) ?? false }

    func put(_ picture: StandInPicture, _ frameLane: FrameLane) -> Bool {
        return condition.withLock({
            order = StandInOrder(picture: picture, frameLane: frameLane)
            return hasWork
        })
    }

    func clear() {
        condition.withLock({
            order = nil
            window.pointer = nil
        })
    }

    func noteAnswer(at time: TimeInterval) -> Bool {
        return condition.withLock({
            turn.lastAnswer = time
            window.pointer = nil
            return hasWork
        })
    }

    // MARK: - Window

    func point(at position: Point?) -> Bool {
        return condition.withLock({
            window.moves &+= 1
            window.pointer = StandInPointer(position: position, number: window.moves)
            return hasWork
        })
    }

    func setCursorReport(_ show: (@Sendable (CursorKind) -> Void)?) {
        condition.withLock({ window.showCursor = show })
    }

    func report(_ made: StandInReport) {
        let show: (@Sendable (CursorKind) -> Void)? = condition.withLock({
            window.report.merge(made)
            return window.showCursor
        })
        if let cursor: CursorKind = made.cursor { show?(cursor) }
    }

    func takeReport() -> StandInReport {
        return condition.withLock({
            defer { window.report = StandInReport() }
            return window.report
        })
    }

    // MARK: - Ticks

    func wantsTick(at time: TimeInterval) -> Bool {
        return condition.withLock({
            guard hasWork, turn.pauses == 0, !turn.isQueued, time - turn.lastAnswer > Self.patience else { return false }
            turn.isQueued = true
            return true
        })
    }

    func work(_ body: (StandInOrder, StandInPointer?) -> Void) {
        let current: (StandInOrder, StandInPointer?)? = condition.withLock({
            turn.isQueued = false
            guard turn.pauses == 0, RenderClock.now - turn.lastAnswer > Self.patience else { return nil }
            turn.isWorking = order != nil
            return order.map({ ($0, window.pointer) })
        })
        guard let current: (StandInOrder, StandInPointer?) else { return }
        body(current.0, current.1)
        condition.withLock({
            turn.isWorking = false
            condition.broadcast()
        })
    }

    func pause() {
        condition.withLock({
            turn.pauses += 1
            while turn.isWorking { condition.wait() }
        })
    }

    func resume(at time: TimeInterval) {
        condition.withLock({
            turn.pauses -= 1
            turn.lastAnswer = time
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

// MARK: - StandInTurn

private struct StandInTurn {
    var pauses: Int = 0
    var isQueued: Bool = false
    var isWorking: Bool = false
    var lastAnswer: TimeInterval = RenderClock.now
}

// MARK: - StandInWindow

private struct StandInWindow {
    var pointer: StandInPointer?
    var moves: UInt = 0
    var showCursor: (@Sendable (CursorKind) -> Void)?
    var report: StandInReport = StandInReport()
}
