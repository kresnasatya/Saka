import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct HoverBesideScriptTests {
    private static let blue: BrowserColor = BrowserColor(cssName: "blue")
    private static let gold: BrowserColor = BrowserColor(cssName: "gold")
    private static let rules: String = """
        #box { width: 200px; height: 40px; background-color: blue; }
        #box:hover { background-color: gold; height: 90px; cursor: pointer; }
        #after { width: 200px; height: 20px; background-color: red; }
        """

    @Test func colorAndSizeChangeDuringAScript() async throws {
        try await Self.open("") { page in
            let before: CGFloat = try #require(page.box("red")?.top)
            page.point(over: "box")

            let found: Bool = page.stayBusy(until: { page.box("gold") != nil })

            #expect(found, "the box was not hovered")
            #expect(page.box("gold").map({ $0.bottom - $0.top }) == 90)
            #expect(page.box("red")?.top == before + 50, "what comes after did not move")
        }
    }

    @Test func leavingIsSeenDuringAScriptToo() async throws {
        try await Self.open("") { page in
            page.point(over: "box")
            #expect(page.stayBusy(until: { page.box("gold") != nil }))
            page.tab.standIn.point(at: nil)
            #expect(page.stayBusy(until: { page.box("gold") == nil && page.box("blue") != nil }))
        }
    }

    @Test func theCursorIsReported() async throws {
        try await Self.open("") { page in
            let seen: Cursors = Cursors()
            page.tab.standIn.reportCursor(to: { seen.add($0) })
            page.point(over: "box")
            #expect(page.stayBusy(until: { seen.all.contains(.pointer) }))
        }
    }

    @Test func aHoverReachesDescendantsSiblingsAndHas() async throws {
        let style: String = """
            #box:hover b { color: gold; } #box:hover + #after { background-color: gold; } body:has(#box:hover) #far { background-color: gold; }
            #far { width: 10px; height: 10px; background-color: black; } #box:hover { background-color: white; }
            """
        try await Self.open(style, body: "<div id=box><b>in</b></div><div id=after></div><div id=far></div>") { page in
            page.point(over: "box")
            #expect(page.stayBusy(until: { page.boxes("gold").count == 2 }), "a sibling or :has() was missed: \(page.boxes("gold"))")
            #expect(page.textColor("in") == Self.gold)
        }
    }

    @Test func thePageTakesOverAndSendsItsEventsOnceAndInOrder() async throws {
        try await Self.open("") { page in
            page.tab.rootFrame.js.run(script: "test", code: """
                var log = [], box = document.getElementById('box'), after = document.getElementById('after');
                ['mouseover', 'mouseout', 'mousemove'].forEach(function (type) {
                    [box, after].forEach(function (el) { el.addEventListener(type, function (e) { log.push(type + ':' + e.target.id); }); });
                });
                """)
            for _ in 0..<5 { page.move(over: "after") }
            page.move(over: "box")
            #expect(page.stayBusy(until: { page.box("gold") != nil }))

            try await page.run(for: 0.2)

            #expect(page.tab.rootFrame.js.evaluate("log.join()") == "mouseover:box,mousemove:box")
            #expect(page.box("gold") != nil)
            #expect(page.browser.cursor == .pointer)
        }
    }

    @Test func thePageKeepsTheHoverWhileItTakesOver() async throws {
        try await Self.open("") { page in
            page.move(over: "box")
            #expect(page.stayBusy(until: { page.box("gold") != nil }))
            var missed: Int = 0
            for _ in 0..<25 {
                page.browser.advanceFrame(at: RenderClock.now)
                if page.box("gold") == nil { missed += 1 }
                try await Task.sleep(for: .milliseconds(8))
                if page.box("gold") == nil { missed += 1 }
            }
            #expect(missed == 0, "the hover flickered")
        }
    }

    @Test func anElementThatTheScriptRemovesIsNotHoveredAfterwards() async throws {
        try await Self.open("") { page in
            page.move(over: "box")
            #expect(page.stayBusy(until: { page.box("gold") != nil }))
            page.tab.rootFrame.js.run(script: "test", code: "document.getElementById('box').remove();")

            try await page.run(for: 0.2)

            #expect(page.box("gold") == nil && page.box("blue") == nil)
            #expect(page.box("red") != nil)
        }
    }

    @Test func aTransitionGoesOnWithoutStartingAgain() async throws {
        try await Self.open("#box { transition: width 1s linear; } #box:hover { width: 400px; height: 40px; }") { page in
            page.move(over: "box")
            var widths: [CGFloat] = []
            _ = page.stayBusy(until: {
                if let width: CGFloat = page.box("gold").map({ $0.right - $0.left }) { widths.append(width) }
                return (widths.last ?? 0) > 280
            })
            #expect(Set(widths).count > 5, "the transition did not run: \(widths)")

            for _ in 0..<30 {
                page.browser.advanceFrame(at: RenderClock.now)
                try await Task.sleep(for: .milliseconds(8))
                if let width: CGFloat = page.box("gold").map({ $0.right - $0.left }) { widths.append(width) }
            }

            #expect(widths == widths.sorted(), "the transition started again: \(widths)")
            #expect((widths.last ?? 0) > 300)
        }
    }

    @Test func aFreePageHoversAlone() async throws {
        try await Self.open("") { page in
            page.move(over: "box")
            let drewAlone: Bool = try await page.run(until: {
                page.box("gold") != nil && page.browser.frameLane.read({ $0.tabs.current.display.revisions.paint }) < 1 << 32
            })
            #expect(drewAlone, "the page did not draw the hover itself")
            #expect(try await page.run(until: { !page.tab.standIn.isWatching }), "the stand-in went on watching")
        }
    }

    // MARK: - Helpers

    private final class Cursors: @unchecked Sendable {
        private let lock: NSLock = NSLock()
        private var kinds: [CursorKind] = []

        func add(_ kind: CursorKind) { lock.withLock({ kinds.append(kind) }) }
        var all: [CursorKind] { lock.withLock({ kinds }) }
    }

    @MainActor
    private struct HoverPage {
        let tab: BrowserTab
        let browser: Browser

        func point(over id: String) {
            tab.standIn.point(at: middle(of: id))
        }

        func move(over id: String) {
            let point: Point = middle(of: id)
            browser.handleHover(MouseInput(position: Point(x: point.x * browser.pageZoom, y: point.y * browser.pageZoom)))
        }

        func stayBusy(until isDone: () -> Bool) -> Bool {
            let end: Date = Date().addingTimeInterval(5)
            while Date() < end {
                if isDone() { return true }
                Thread.sleep(forTimeInterval: 0.01)
            }
            return false
        }

        func run(until isDone: () -> Bool) async throws -> Bool {
            let end: Date = Date().addingTimeInterval(20)
            while Date() < end {
                if isDone() { return true }
                browser.advanceFrame(at: RenderClock.now)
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

        func boxes(_ color: String) -> [Rect] {
            let wanted: BrowserColor = BrowserColor(cssName: color)
            return list.compactMap({ (op: DisplayOp) -> Rect? in
                guard case .rect(let rect, let found) = op, found == wanted else { return nil }
                return rect
            })
        }

        func box(_ color: String) -> Rect? { boxes(color).first }

        func textColor(_ word: String) -> BrowserColor? {
            return list.compactMap({ (op: DisplayOp) -> BrowserColor? in
                guard case .text(let text, _, let color, _) = op, text.contains(word) else { return nil }
                return color
            }).first
        }

        private var list: [DisplayOp] { browser.frameLane.read({ $0.tabs.current.display.displayList }) }

        private func middle(of id: String) -> Point {
            let frame: Frame = tab.rootFrame
            let element: ElementRef? = treeToList(frame.nodes).compactMap({ $0.element }).first(where: { $0.attributes["id"] == id })
            guard let rect: Rect = element.flatMap({ frame.boundingRect(of: $0.id) }) else { preconditionFailure("no element \(id)") }
            return Point(x: (rect.left + rect.right) / 2, y: (rect.top + rect.bottom) / 2)
        }
    }

    private static func open(
        _ style: String, body: String = "<div id=box></div><div id=after></div>", _ check: (HoverPage) async throws -> Void
    ) async throws {
        let html: String = "<!doctype html><html><head><style>\(rules) \(style)</style></head><body>\(body)</body></html>"
        try await ScriptedSite(files: ["/": html]).open { tab in
            let browser: Browser = try #require(tab.browser)
            browser.usesAsyncLayout = true
            browser.drawsBesideScripts = true
            defer { tab.standIn.dismiss() }
            for _ in 0..<5 {
                browser.advanceFrame(at: RenderClock.now)
                try #require(await ScriptedSite.wait({
                    browser.notePageAnswers()
                    return browser.isRenderIdle
                }))
            }
            try await check(HoverPage(tab: tab, browser: browser))
        }
    }
}
