import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct PaintDuringLayoutTests {
    private static let rules: String = """
        .bar { width: 400px; height: 20px; background-color: blue; }
        .link { height: 40px; cursor: pointer; }
        @keyframes grow { from { width: 400px; } to { width: 100px; } }
        @keyframes slide { from { transform: translate(0px, 0px); } to { transform: translate(400px, 0px); } }
        @keyframes fade { from { opacity: 1; } to { opacity: 0.2; } }
        """

    @Test func anAnimationShowsItsStepsWhenPassesAreLongerThanAFrame() async throws {
        try await Self.open(".bar { animation: 4s infinite linear grow; }") { tab, browser in
            let first: DispatchSemaphore = Self.holdLane(of: tab)
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            for _ in 0..<5 { browser.advanceFrame() }
            let before: String = displaySignature(tab.displayList)
            let second: DispatchSemaphore = Self.holdLane(of: tab)
            defer { second.signal() }

            first.signal()
            #expect(await ScriptedSite.wait({ displaySignature(tab.displayList) != before }), "the finished step was not painted")

            #expect(tab.rootFrame.isLayoutInFlight, "the next pass did not start")
        }
    }

    @Test func aStepOfAnAnimationInAnIframeIsShownToo() async throws {
        let inner: String = "<style>\(Self.rules) .bar { animation: 4s infinite linear grow; }</style><div class=bar></div>"
        try await Self.open("", body: "<iframe src='/inner'></iframe>", files: ["/inner": inner]) { tab, browser in
            let first: DispatchSemaphore = Self.holdLane(of: tab)
            browser.advanceFrame()
            try #require(tab.allFrames.contains(where: { $0.isLayoutInFlight }))
            for _ in 0..<5 { browser.advanceFrame() }
            let before: String = displaySignature(tab.displayList)

            first.signal()

            #expect(await ScriptedSite.wait({ displaySignature(tab.displayList) != before }), "the finished step was not painted")
        }
    }

    @Test func aChangedTextIsNotPaintedWithTheBoxesOfAnOlderStep() async throws {
        try await Self.open(".bar { animation: 4s infinite linear grow; }") { tab, browser in
            let first: DispatchSemaphore = Self.holdLane(of: tab)
            browser.advanceFrame()
            browser.advanceFrame()
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('text').textContent = 'a new and longer text'")
            browser.advanceFrame()
            let before: String = displaySignature(tab.displayList)
            let second: DispatchSemaphore = Self.holdLane(of: tab)

            first.signal()
            try await Task.sleep(for: .milliseconds(100))
            #expect(displaySignature(tab.displayList) == before, "the new text was painted before it was laid out")

            second.signal()
            #expect(await ScriptedSite.wait({ displaySignature(tab.displayList) != before }))
        }
    }

    @Test func theHoveredElementAndTheCursorAreFoundDuringAPass() async throws {
        try await Self.open("") { tab, browser in
            let link: ElementRef = try #require(Self.element("link", in: tab))
            let place: Rect = try #require(tab.rootFrame.boundingRect(of: link.id))
            let gate: DispatchSemaphore = try Self.startHeldPass(tab, browser)
            defer { gate.signal() }

            browser.handleHover(MouseInput(position: Point(x: (place.left + 5) * browser.pageZoom, y: (place.top + 5) * browser.pageZoom)))
            browser.advanceFrame()

            #expect(tab.rootFrame.isLayoutInFlight)
            #expect(tab.rootFrame.state.runtime.interaction.pointed.hovered.contains(link.id))
            #expect(browser.cursor == .pointer)
        }
    }

    @Test(arguments: ["fade", "slide"])
    func aFadeOrAMoveGoesOnDuringAPass(animation: String) async throws {
        try await Self.open(".bar { animation: 4s infinite linear \(animation); }") { tab, browser in
            let gate: DispatchSemaphore = try Self.startHeldPass(tab, browser)
            defer { gate.signal() }
            browser.advanceFrame()
            let before: String = Self.effects(shownBy: browser)

            for _ in 0..<10 { browser.advanceFrame() }

            #expect(await ScriptedSite.wait({ Self.effects(shownBy: browser) != before }), "nothing moved during the pass")
            #expect(tab.rootFrame.isLayoutInFlight)
        }
    }

    @Test func aMoveDuringAPassKeepsTheSizeOfThePaintedLayout() async throws {
        try await Self.open(".bar { animation: 4s infinite linear slide; }") { tab, browser in
            let shown: Size = browser.presentedFrame.displayedLayoutSize
            let gate: DispatchSemaphore = try Self.startHeldPass(tab, browser)
            defer { gate.signal() }

            for _ in 0..<5 { browser.advanceFrame() }

            #expect(browser.presentedFrame.displayedLayoutSize == shown)
        }
    }

    // MARK: - Helpers

    private static func open(
        _ style: String,
        body: String = "<div class=bar></div><p id=text>text</p><div class=link id=link>link</div>",
        files: [String: String] = [:],
        _ check: (BrowserTab, Browser) async throws -> Void
    ) async throws {
        let page: String = "<!doctype html><html><head><style>\(rules) \(style)</style></head><body>\(body)</body></html>"
        try await ScriptedSite(files: files.merging(["/": page], uniquingKeysWith: { (_, new) in new })).open { tab in
            let browser: Browser = try #require(tab.browser)
            try #require(await ScriptedSite.wait({ tab.allFrames.count > files.count && !tab.isLoading }))
            for _ in 0..<3 {
                browser.advanceFrame()
                try #require(await ScriptedSite.wait({ browser.isRenderIdle }))
            }
            browser.usesAsyncLayout = true
            try await check(tab, browser)
        }
    }

    private static func holdLane(of tab: BrowserTab) -> DispatchSemaphore {
        let gate: DispatchSemaphore = DispatchSemaphore(value: 0)
        tab.renderLane.perform({ _ = gate.wait(timeout: .now() + 30) })
        return gate
    }

    private static func startHeldPass(_ tab: BrowserTab, _ browser: Browser) throws -> DispatchSemaphore {
        let gate: DispatchSemaphore = holdLane(of: tab)
        tab.rootFrame.js.run(script: "test", code: "document.getElementById('text').textContent = 'changed'")
        browser.advanceFrame()
        try #require(tab.rootFrame.isLayoutInFlight)
        return gate
    }

    private static func effects(shownBy browser: Browser) -> String {
        return browser.presentedFrame.content.placements.compactMap({ $0.effect.map({ "\($0)" }) }).joined(separator: "|")
    }

    private static func element(_ id: String, in tab: BrowserTab) -> ElementRef? {
        return treeToList(tab.rootFrame.nodes).compactMap({ $0.element }).first(where: { $0.attributes["id"] == id })
    }
}
