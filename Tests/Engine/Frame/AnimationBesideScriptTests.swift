import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct AnimationBesideScriptTests {
    private static let rules: String = """
        .bar { width: 400px; height: 20px; background-color: blue; }
        @keyframes grow { from { width: 400px; } to { width: 100px; } }
        @keyframes slide { from { transform: translate(0px, 0px); } to { transform: translate(400px, 0px); } }
        @keyframes read { from { font-size: 10px; } to { font-size: 400px; } }
        @keyframes tint { from { background-color: rgb(0, 0, 0); } to { background-color: rgb(250, 0, 0); } }
        """

    @Test func aMoveGoesOn() async throws {
        try await Self.open(".bar { animation: 20s infinite linear slide; }") { page in
            let moves: [CGFloat] = page.whileBusy(untilOver: 5, { $0.presentedFrame.content.placements.compactMap(\.effect).map(\.translation.x).max() })

            #expect(Set(moves).count > 5, "the box stood still: \(moves)")
            #expect(moves == moves.sorted())
        }
    }

    @Test func aWidthGoesOnAndLaysOutWhatIsBesideIt() async throws {
        try await Self.open(".bar { animation: 20s infinite linear grow; float: left; } #after { float: left; width: 30px; height: 20px; background-color: red; }") { page in
            let widths: [CGFloat] = page.whileBusy(untilOver: 5, { Self.box("blue", in: $0).map({ $0.right - $0.left }) })
            let after: [CGFloat] = page.whileBusy(untilOver: 2, { Self.box("red", in: $0).map(\.left) })

            #expect(Set(widths).count > 5, "the width stood still: \(widths)")
            #expect(widths == widths.sorted(by: >))
            #expect(Set(after).count > 2, "the box beside it stood still: \(after)")
        }
    }

    @Test func childrenInheritAFontSizeThatGrows() async throws {
        try await Self.open("#text { animation: 20s infinite linear read; }", body: "<p id=text>out <b><i>inner</i></b></p>") { page in
            let heights: [CGFloat] = page.whileBusy(untilOver: 3, { Self.text("inner", in: $0).map({ $0.bottom - $0.top }) })
            #expect(Set(heights).count > 3, "the text inside kept its size: \(heights)")
        }
    }

    @Test func childrenInheritAFontSizeThatGrowsWhenThePageIsFreeToo() async throws {
        try await Self.open("#text { animation: 20s infinite linear read; }", body: "<p id=text>out <b><i>inner</i></b></p>") { page in
            let before: CGFloat = try #require(Self.text("inner", in: page.browser).map({ $0.bottom - $0.top }))
            try await page.run(for: 0.3)
            let after: CGFloat = try #require(Self.text("inner", in: page.browser).map({ $0.bottom - $0.top }))
            #expect(after > before)
        }
    }

    @Test func aColorGoesOn() async throws {
        try await Self.open(".bar { animation: 20s infinite linear tint; }") { page in
            let signatures: [String] = page.whileBusy(untilOver: 5, { displaySignature(Self.list(of: $0)) })
            #expect(Set(signatures).count > 5)
        }
    }

    @Test func thePageDoesNotJumpBackAfterTheScript() async throws {
        try await Self.open(".bar { animation: 20s infinite linear grow; }") { page in
            var widths: [CGFloat] = page.whileBusy(0.4, { Self.box("blue", in: $0).map({ $0.right - $0.left }) })
            for _ in 0..<20 {
                page.browser.advanceFrame(at: RenderClock.now)
                try await Task.sleep(for: .milliseconds(8))
                if let width: CGFloat = Self.box("blue", in: page.browser).map({ $0.right - $0.left }) { widths.append(width) }
            }
            #expect(widths == widths.sorted(by: >), "the box jumped back: \(widths)")
            #expect(Set(widths.suffix(20)).count > 5)
        }
    }

    @Test func anAnimationThatEndsDuringAScriptShowsItsEndAndIsFinishedByThePage() async throws {
        try await Self.open(".bar { animation: 0.3s linear grow; }", (2, true)) { page in
            let widths: [CGFloat] = page.whileBusy(0.7, { Self.box("blue", in: $0).map({ $0.right - $0.left }) })
            #expect(widths.last == 100)
            try #require(page.tab.rootFrame.dom.animatedNodes.count == 1)

            #expect(await ScriptedSite.wait({ page.browser.advanceFrame(at: RenderClock.now); return page.tab.rootFrame.dom.animatedNodes.isEmpty }))
            #expect(Self.box("blue", in: page.browser).map({ $0.right - $0.left }) == 100)
            #expect(await ScriptedSite.wait({ page.browser.advanceFrame(at: RenderClock.now); return !page.tab.standIn.isWatching }))
        }
    }

    @Test func aScriptThatAsksForASizeDuringATickGetsTheRightOne() async throws {
        try await Self.open(".bar { animation: 20s infinite linear grow; }") { page in
            let busy: String = "var end = Date.now() + 200; while (Date.now() < end) {}"
            page.tab.rootFrame.js.run(script: "test", code: "var heights = [];")
            for height: Int in [33, 44, 55] {
                page.tab.rootFrame.js.run(
                    script: "test",
                    code: "\(busy) document.getElementById('text').style = 'display: block; height: \(height)px'; heights.push(document.getElementById('text').getBoundingClientRect().height);"
                )
            }
            #expect(page.tab.rootFrame.js.evaluate("heights.join()") == "33,44,55")
        }
    }

    @Test func aPageWithoutAnimationsIsNotWatched() async throws {
        try await Self.open("") { page in
            #expect(!page.tab.standIn.isWatching)
        }
    }

    @Test func aHiddenWindowIsNotWatched() async throws {
        try await Self.open(".bar { animation: 20s infinite linear grow; }") { page in
            try #require(page.tab.standIn.isWatching)
            page.browser.isWindowVisible = false
            #expect(!page.tab.standIn.isWatching)
        }
    }

    @Test func aFreePageDrawsAlone() async throws {
        try await Self.open(".bar { animation: 20s infinite linear grow; }") { page in
            try #require(await page.answerInTime(frames: 20), "the page was never free")
            #expect(page.browser.frameLane.read({ $0.tabs.current.display.revisions.paint }) < 1 << 32)
        }
    }

    @Test func withTheSwitchOffNothingMoves() async throws {
        try await Self.open(".bar { animation: 20s infinite linear slide; }", (6, false)) { page in
            let moves: [CGFloat] = page.whileBusy(0.2, { $0.presentedFrame.content.placements.compactMap(\.effect).map(\.translation.x).max() })
            #expect(Set(moves).count == 1)
        }
    }

    // MARK: - Helpers

    @MainActor
    private struct BusyPage {
        let tab: BrowserTab
        let browser: Browser

        func whileBusy<Value>(_ seconds: TimeInterval, _ look: (Browser) -> Value?) -> [Value] {
            let end: Date = Date().addingTimeInterval(seconds)
            var seen: [Value] = []
            while Date() < end {
                Thread.sleep(forTimeInterval: 0.01)
                if let value: Value = look(browser) { seen.append(value) }
            }
            return seen
        }

        func whileBusy<Value: Hashable>(untilOver count: Int, _ look: (Browser) -> Value?) -> [Value] {
            let end: Date = Date().addingTimeInterval(5)
            var seen: [Value] = []
            while Date() < end, Set(seen).count <= count {
                Thread.sleep(forTimeInterval: 0.01)
                if let value: Value = look(browser) { seen.append(value) }
            }
            return seen
        }

        func answerInTime(frames: Int) async throws -> Bool {
            let end: Date = Date().addingTimeInterval(20)
            var last: TimeInterval = RenderClock.now
            var inTime: Int = 0
            while Date() < end {
                let now: TimeInterval = RenderClock.now
                inTime = now - last < 0.03 ? inTime + 1 : 0
                if inTime == frames { return true }
                last = now
                browser.advanceFrame(at: now)
                try await Task.sleep(for: .milliseconds(8))
            }
            return false
        }

        func run(for seconds: TimeInterval) async throws {
            let end: Date = Date().addingTimeInterval(seconds)
            while Date() < end {
                browser.advanceFrame(at: RenderClock.now)
                try await Task.sleep(for: .milliseconds(8))
            }
        }
    }

    private static func open(
        _ style: String,
        body: String = "<div class=bar></div><div id=after></div><p id=text>text</p>",
        _ setting: (frames: Int, isOn: Bool) = (6, true),
        _ check: (BusyPage) async throws -> Void
    ) async throws {
        let html: String = "<!doctype html><html><head><style>\(rules) \(style)</style></head><body>\(body)</body></html>"
        try await ScriptedSite(files: ["/": html]).open { tab in
            let browser: Browser = try #require(tab.browser)
            browser.usesAsyncLayout = true
            browser.drawsBesideScripts = false
            defer { tab.standIn.dismiss() }
            for frame: Int in 1...setting.frames {
                if frame == setting.frames { browser.drawsBesideScripts = setting.isOn }
                browser.advanceFrame(at: RenderClock.now)
                try #require(await ScriptedSite.wait({
                    browser.notePageAnswers()
                    return browser.isRenderIdle || tab.standIn.isWatching
                }))
            }
            try await check(BusyPage(tab: tab, browser: browser))
        }
    }

    private static func list(of browser: Browser) -> [DisplayOp] {
        return browser.frameLane.read({ $0.tabs.current.display.displayList })
    }

    private static func box(_ color: String, in browser: Browser) -> Rect? {
        let wanted: BrowserColor = BrowserColor(cssName: color)
        return list(of: browser).compactMap({ (op: DisplayOp) -> Rect? in
            guard case .rect(let rect, let found) = op, found == wanted else { return nil }
            return rect
        }).first
    }

    private static func text(_ word: String, in browser: Browser) -> Rect? {
        return list(of: browser).compactMap({ (op: DisplayOp) -> Rect? in
            guard case .text(let text, _, _, let rect) = op, text.contains(word) else { return nil }
            return rect
        }).first
    }
}
