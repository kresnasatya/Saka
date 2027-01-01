import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct FrameLaneTests {
    @Test func aFinishedFrameIsShownWhileTheMainThreadIsBlocked() async throws {
        try await Self.open { browser, tab in
            let shown: ShownFrames = ShownFrames(browser)
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('box').style = 'height: 300px; background-color: green'")
            browser.advanceFrame()
            Self.blockMain(until: { shown.countAwayFromMain > 0 })

            #expect(shown.countAwayFromMain > 0, "the frame waited for the main thread")
            #expect(browser.frameLane.read({ !$0.work.isInFlight }))
        }
    }

    @Test func everyFrameHasANewNumber() async throws {
        try await Self.open { browser, tab in
            let shown: ShownFrames = ShownFrames(browser)
            for step: Int in 0..<10 {
                tab.rootFrame.js.run(script: "test", code: "document.getElementById('box').style = 'height: \(1000 + step)px'")
                browser.advanceFrame()
                tab.scrollTo(offset: CGFloat(step * 3))
                try? await Task.sleep(for: .milliseconds(3))
            }
            #expect(await ScriptedSite.wait({ browser.isRenderIdle }))

            let revisions: [PresentedRevision] = shown.all.map(\.revision)
            #expect(revisions.count > 10)
            for (earlier, later) in zip(revisions, revisions.dropFirst()) {
                #expect(earlier.isOlder(than: later) && !later.isOlder(than: earlier))
            }
        }
    }

    @Test func aScrollBetweenTwoFramesIsShownAtOnceAndKept() async throws {
        try await Self.open { browser, tab in
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('box').style = 'height: 3100px'")
            browser.advanceFrame()
            let shown: ShownFrames = ShownFrames(browser)

            tab.scrollTo(offset: 40)

            #expect(shown.all.last?.viewport.contentOffset.scroll == 40)
            #expect(await ScriptedSite.wait({ browser.isRenderIdle }))
            #expect(shown.all.allSatisfy({ $0.viewport.contentOffset.scroll == 40 }), "the finished frame jumped back")
        }
    }

    @Test func aFrameOfAClosedTabIsNotShown() async throws {
        try await Self.open { browser, tab in
            let data: FrameSnapshot = Self.snapshot(revision: 99)
            browser.advanceFrame()
            browser.closeTab(tab)
            let shown: ShownFrames = ShownFrames(browser)

            browser.frameLane.commit(data, of: tab.laneID)
            #expect(await ScriptedSite.wait({ browser.isRenderIdle }))

            #expect(shown.all.isEmpty)
            #expect(browser.frameLane.read({ $0.tabs[tab.laneID] }) == nil)
        }
    }

    @Test func aFrameOfAnotherTabIsNotShown() async throws {
        try await Self.open { browser, tab in
            browser.frameLane.open(TabID(), zoom: 1)
            let other: TabID = TabID()
            browser.frameLane.open(other, zoom: 1)
            let shown: ShownFrames = ShownFrames(browser)

            browser.frameLane.commit(Self.snapshot(revision: 99), of: other)
            #expect(await ScriptedSite.wait({ browser.isRenderIdle }))

            #expect(shown.all.isEmpty)
            #expect(browser.frameLane.read({ $0.tabs.current.display.revisions.paint }) != 99)
            #expect(tab === browser.activeTab)
        }
    }

    @Test func aFrameOfThePageThatIsOlderThanTheOneDrawnForItIsDropped() async throws {
        try await Self.open { browser, tab in
            let revision: () -> UInt = { browser.frameLane.read({ $0.tabs.current.display.revisions.paint }) }
            browser.frameLane.standIn(Self.snapshot(revision: 500, time: 20), of: tab.laneID)
            #expect(revision() == 500)

            browser.frameLane.commit(Self.snapshot(revision: 501, time: 19), of: tab.laneID)
            #expect(revision() == 500, "the page jumped back")

            browser.frameLane.commit(Self.snapshot(revision: 502, time: 21), of: tab.laneID)
            #expect(revision() == 502)
            browser.frameLane.commit(Self.snapshot(revision: 503, time: 3), of: tab.laneID)
            #expect(revision() == 503, "the page has to win once it is back")
        }
    }

    @Test func aFrameDrawnForThePageKeepsWhereTheUserScrolled() async throws {
        try await Self.open { browser, tab in
            tab.scrollTo(offset: 40)
            browser.frameLane.standIn(Self.snapshot(revision: 500, time: 20), of: tab.laneID)
            #expect(browser.activeTabScroll == 40)
        }
    }

    @Test func aLaneWithoutATabIsIdle() {
        let lane: FrameLane = FrameLane(measure: MeasureTime(path: nil))
        lane.drawAgain()
        #expect(lane.isIdle)
    }

    // MARK: - Helpers

    private static func blockMain(until isDone: () -> Bool) {
        let deadline: Date = Date().addingTimeInterval(10)
        while !isDone(), Date() < deadline { Thread.sleep(forTimeInterval: 0.002) }
    }

    private static func snapshot(revision: UInt, time: TimeInterval = 0) -> FrameSnapshot {
        return FrameSnapshot(
            scroll: ScrollState(scroll: 0, interestTop: 0, interestBottom: 1000, maxScroll: 0),
            display: DisplaySnapshot(ops: [], updates: nil, revision: revision, canvasBackground: nil),
            preferences: ColorPreferences(prefersDark: false, usesForcedColors: false),
            layout: PaintedLayout(size: Size(width: 100, height: 100), time: time)
        )
    }

    private static func open(_ check: (Browser, BrowserTab) async throws -> Void) async throws {
        let page: String = "<html><head><style>#box { height: 3000px; background-color: blue; }</style></head><body><div id=box>box</div></body></html>"
        try await ScriptedSite(files: ["/": page]).open { tab in
            let browser: Browser = try #require(tab.browser)
            for _ in 0..<2 {
                browser.advanceFrame()
                try #require(await ScriptedSite.wait({ browser.isRenderIdle }))
            }
            try await check(browser, tab)
        }
    }
}
