import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct InputBeforeFirstLayoutTests {
    private static let html: String = """
        <html><head><style>body { margin: 0 } a { display: block; width: 200px; height: 100px } iframe { width: 200px; height: 100px }</style></head>
        <body><a id=a href="/next">link</a><div style="height: 5000px"></div><p>marker</p></body></html>
        """
    private static let watch: String = """
        var log = []; ['pointermove', 'click'].forEach(function (type) { document.addEventListener(type, function (event) { event.preventDefault(); log.push(type + ':' + event.target.id); }); });
        """
    private static let inside: Point = Point(x: 50, y: 50)

    // MARK: - Mouse

    @Test func aMoveWaitsForTheFirstLayout() async throws {
        try await Self.open { tab in
            try Self.startFirstLayout(in: tab)
            tab.move(MouseInput(position: Self.inside))
            tab.deliverPointerMove()
            #expect(tab.rootFrame.js.evaluate("log.join()") == "")

            try await Self.finishLayout(of: tab.rootFrame)
            tab.move(MouseInput(position: Self.inside))
            tab.deliverPointerMove()
            #expect(tab.rootFrame.js.evaluate("log.join()") == "pointermove:a")
        }
    }

    @Test func aClickBeforeTheFirstLayoutHitsNothing() async throws {
        try await Self.open { tab in
            try Self.startFirstLayout(in: tab)
            tab.click(x: Self.inside.x, y: Self.inside.y)
            #expect(tab.rootFrame.js.evaluate("log.join()") == "")

            try await Self.finishLayout(of: tab.rootFrame)
            tab.click(x: Self.inside.x, y: Self.inside.y)
            #expect(tab.rootFrame.js.evaluate("log.join()") == "click:a")
        }
    }

    @Test func thereIsNoLinkBeforeTheFirstLayout() async throws {
        try await Self.open { tab in
            try Self.startFirstLayout(in: tab)
            #expect(tab.linkURL(at: Self.inside.x, y: Self.inside.y) == nil)

            try await Self.finishLayout(of: tab.rootFrame)
            #expect(tab.linkURL(at: Self.inside.x, y: Self.inside.y)?.path == "/next")
        }
    }

    @Test func aMoveOverAnIframeWaitsForTheLayoutOfItsPage() async throws {
        try await Self.open { tab in
            tab.rootFrame.js.run(script: "test", code: "var f = document.createElement('iframe'); document.body.prepend(f); f.contentDocument.body.innerHTML = '<p>text</p>';")
            tab.rootFrame.settleLayout()
            let child: Frame = try #require(tab.allFrames.first(where: { $0 !== tab.rootFrame }))
            child.settleLayout()
            tab.rootFrame.settleLayout()
            try #require(tab.rootFrame.pointerTarget(at: Self.inside)?.frame === child)

            try Self.startFirstLayout(in: tab, of: child)
            #expect(tab.rootFrame.pointerTarget(at: Self.inside) == nil)

            try await Self.finishLayout(of: child)
            #expect(tab.rootFrame.pointerTarget(at: Self.inside)?.frame === child)
        }
    }

    // MARK: - Painting

    @Test func scrollingBeforeTheFirstLayoutPaintsOnceItIsDone() async throws {
        try await Self.open { tab in
            let frame: Frame = tab.rootFrame
            frame.paint()
            frame.setScroll(4800)
            try Self.startFirstLayout(in: tab, of: frame)
            frame.repaintForScroll()
            #expect(frame.needsPaint)

            try await Self.finishLayout(of: frame)
            frame.setNeedsPaint()
            frame.paint()
            #expect(Self.paints("marker", in: frame))
        }
    }

    @Test func thereIsNoScrollbarBeforeTheFirstLayout() async throws {
        try await Self.open { tab in
            try Self.startFirstLayout(in: tab)
            #expect(tab.scrollbarCommands().isEmpty)

            try await Self.finishLayout(of: tab.rootFrame)
            #expect(tab.scrollbarCommands().count == 1)
        }
    }

    // MARK: - Helpers

    private static func open(_ check: (BrowserTab) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": html]).open { tab in
            tab.rootFrame.js.run(script: "watch", code: watch)
            tab.rootFrame.settleLayout()
            try await check(tab)
        }
    }

    private static func startFirstLayout(in tab: BrowserTab, of target: Frame? = nil) throws {
        let frame: Frame = target ?? tab.rootFrame
        let browser: Browser = try #require(tab.browser)
        browser.usesAsyncLayout = true
        frame.setLayoutTree(nil)
        frame.setNeedsLayout()
        frame.render()
        try #require(frame.isLayoutInFlight)
    }

    private static func finishLayout(of frame: Frame) async throws {
        try #require(await ScriptedSite.wait({ !frame.isLayoutInFlight }))
    }

    private static func paints(_ word: String, in frame: Frame) -> Bool {
        return frame.displayList.contains(where: { (op: DisplayOp) -> Bool in
            guard case .text(let text, _, _, _) = op else { return false }
            return text.contains(word)
        })
    }
}
