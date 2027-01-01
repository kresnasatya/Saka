import Foundation
import Testing

@testable import Engine
@testable import TestSupport

private final class Ran: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var items: [String] = []

    var all: [String] { lock.withLock({ items }) }

    func note(_ item: String) {
        lock.withLock({ items.append(item) })
    }
}

@Suite(.serialized)
@MainActor
struct PageHostTests {
    private func wait(_ condition: () -> Bool) async -> Bool {
        return await PageHostWait.until(condition)
    }

    @Test func timersThatAreDueTogetherRunInTheOrderTheyWereSet() async {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        let order: TimerOrder = TimerOrder()
        for number: Int in 0..<200 { _ = tab.later(0, { order.add(number) }) }
        #expect(await ScriptedSite.wait({ order.numbers.count == 200 }))
        #expect(order.numbers == Array(0..<200))
    }

    @Test func anEarlierTimerRunsFirstAlsoWhenItWasSetLater() async {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        let order: TimerOrder = TimerOrder()
        for (number, delay): (Int, TimeInterval) in [(3, 0.06), (2, 0.03), (1, 0), (4, 0.06)] { _ = tab.later(delay, { order.add(number) }) }
        let cancelled: PageWork = tab.later(0.01, { order.add(9) })
        cancelled.cancel()
        #expect(await ScriptedSite.wait({ order.numbers.count == 4 }))
        #expect(order.numbers == [1, 2, 3, 4])
    }

    @Test func performRunsLaterAndInOrder() async {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        let ran: Ran = Ran()
        tab.perform({ ran.note("a") })
        tab.perform({ ran.note("b") })
        ran.note("now")
        #expect(await wait({ ran.all.count == 3 }))
        #expect(ran.all == ["now", "a", "b"])
    }

    @Test func laterWaitsAndACancelledOneNeverRuns() async {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        let ran: Ran = Ran()
        let cancelled: PageWork = tab.later(0.02, { ran.note("cancelled") })
        _ = tab.later(0.04, { ran.note("kept") })
        cancelled.cancel()
        #expect(await wait({ ran.all == ["kept"] }))
        try? await Task.sleep(nanoseconds: 60_000_000)
        #expect(ran.all == ["kept"])
    }

    @Test func fetchHandsTheAnswerBackAndACancelledFetchDropsIt() async {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        let ran: Ran = Ran()
        _ = tab.fetch({ () -> Int in 7 }, then: { (value: Int) -> Void in ran.note("got \(value)") })
        let dropped: PageWork = tab.fetch({ () -> Int in
            try? await Task.sleep(nanoseconds: 30_000_000)
            return 8
        }, then: { (value: Int) -> Void in ran.note("got \(value)") })
        dropped.cancel()
        #expect(await wait({ ran.all == ["got 7"] }))
        try? await Task.sleep(nanoseconds: 80_000_000)
        #expect(ran.all == ["got 7"])
    }

    @Test func workForAGonePageDoesNothing() async {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        let frame: Frame = tab.rootFrame
        let ran: Ran = Ran()
        frame.perform({ (_: Frame) -> Void in ran.note("present") })
        #expect(await wait({ ran.all == ["present"] }))

        frame.perform({ (_: Frame) -> Void in ran.note("gone") })
        frame.later(0.01, { (_: Frame) -> Void in ran.note("late") })
        frame.fetch({ () -> Int in 1 }, then: { (_: Frame, _: Int) -> Void in ran.note("fetched") })
        tab.removeFrame(frame.links.id)
        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(ran.all == ["present"])
        #expect(tab.page(PageRef(frame: frame.links.id, document: frame.dom.id)) == nil)
    }

    @Test func aPageIsFoundOnlyWithItsOwnDocument() {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        let frame: Frame = tab.rootFrame
        #expect(tab.page(frame.pageRef) === frame)
        #expect(tab.page(PageRef(frame: frame.links.id, document: DocumentID.make())) == nil)
    }
}

private enum PageHostWait {
    @MainActor
    static func until(_ condition: () -> Bool) async -> Bool {
        let deadline: Date = Date().addingTimeInterval(10)
        while !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return true
    }
}

// MARK: - TimerOrder

@MainActor
private final class TimerOrder {
    private(set) var numbers: [Int] = []

    nonisolated init() {}

    func add(_ number: Int) { numbers.append(number) }
}
