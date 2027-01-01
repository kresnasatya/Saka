import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized, .timeLimit(.minutes(1)))
@MainActor
struct StyleDuringScriptTests {
    private static let rules: String = """
        .a { width: 10px; } .b { width: 20px; } .c { width: 30px; } .d { width: 40px; }
        .fade { opacity: 1; transition: opacity 1s; } .fade.on { opacity: 0.2; }
        @keyframes grow { from { width: 400px; } to { width: 100px; } }
        @keyframes dim { from { opacity: 0.3; } to { opacity: 0.9; } }
        .bar { width: 400px; height: 20px; } .slide { animation: 4s infinite linear grow; } .dim { animation: 1s dim; }
        div { display: block; }
        """

    @Test func aClassChangedDuringAPassEndsUpRight() async throws {
        try await Self.open("<div id=box class=a></div>") { tab, browser in
            let gate: DispatchSemaphore = Self.holdLane(of: tab)
            defer { gate.signal() }
            Self.run(tab, "document.getElementById('box').className = 'b'")
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            Self.run(tab, "document.getElementById('box').className = 'c'")
            gate.signal()

            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))

            let box: NodeID = try #require(Self.id("box", in: tab))
            #expect(tab.rootFrame.dom[style: box].computed.box.size.width == .px(30))
            #expect(tab.rootFrame.boundingRect(of: box).map({ $0.right - $0.left }) == 30)
        }
    }

    @Test func aNodeRemovedAndANodeAddedDuringAPassAreStyledRight() async throws {
        try await Self.open("<div id=old class=a></div><div id=keep class=b></div>") { tab, browser in
            let gate: DispatchSemaphore = Self.holdLane(of: tab)
            defer { gate.signal() }
            Self.run(tab, "document.getElementById('keep').className = 'c'")
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            Self.run(
                tab,
                """
                document.getElementById('old').remove();
                var added = document.createElement('div'); added.id = 'added'; added.className = 'd';
                document.body.appendChild(added);
                """
            )
            gate.signal()

            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))

            let added: NodeID = try #require(Self.id("added", in: tab))
            let keep: NodeID = try #require(Self.id("keep", in: tab))
            #expect(tab.rootFrame.dom[style: added].computed.box.size.width == .px(40))
            #expect(tab.rootFrame.dom[style: keep].computed.box.size.width == .px(30))
            #expect(Self.id("old", in: tab) == nil)
        }
    }

    @Test func aStylesheetAddedDuringAPassCounts() async throws {
        try await Self.open("<div id=box class=a></div>") { tab, browser in
            let gate: DispatchSemaphore = Self.holdLane(of: tab)
            defer { gate.signal() }
            Self.run(tab, "document.getElementById('box').className = 'b'")
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            Self.run(
                tab,
                "var rule = document.createElement('style'); rule.textContent = '.b { width: 77px; }'; document.head.appendChild(rule);"
            )
            gate.signal()

            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))

            let box: NodeID = try #require(Self.id("box", in: tab))
            #expect(tab.rootFrame.dom[style: box].computed.box.size.width == .px(77))
        }
    }

    @Test func getComputedStyleDuringAPassGivesTheNewestStyle() async throws {
        try await Self.open("<div id=box class=a></div>") { tab, browser in
            let gate: DispatchSemaphore = Self.holdLane(of: tab)
            Self.run(tab, "document.getElementById('box').className = 'b'")
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            Self.run(tab, "document.getElementById('box').className = 'd'")
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.05, execute: { gate.signal() })

            let width: String? = tab.rootFrame.js.evaluate("getComputedStyle(document.getElementById('box')).width")

            #expect(width == "40px")
            #expect(!tab.rootFrame.isLayoutInFlight)
        }
    }

    @Test func aTransitionStartedByAPassShowsItsStartValueAndRunsOnce() async throws {
        try await Self.open("<div id=box class='fade bar'></div>") { tab, browser in
            let gate: DispatchSemaphore = Self.holdLane(of: tab)
            Self.run(tab, "document.getElementById('box').className = 'fade bar on'")
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            gate.signal()

            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))

            let box: NodeID = try #require(Self.id("box", in: tab))
            let dom: DOMTree = tab.rootFrame.dom
            #expect(dom[style: box].computed.visual.effects.opacity == 1)
            let keys: [AnimationKey] = Array(dom.animations(of: box).keys)
            #expect(keys == [AnimationKey.property(.opacity)])
            for _ in 0..<5 { browser.advanceFrame() }
            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))
            #expect(dom[style: box].computed.visual.effects.opacity < 1)
            #expect(dom.animations(of: box).count == 1)
        }
    }

    @Test func aKeyframeAnimationStartedByAPassShowsItsStartValueAndRunsOnce() async throws {
        try await Self.open("<div id=box class=bar></div>") { tab, browser in
            let gate: DispatchSemaphore = Self.holdLane(of: tab)
            Self.run(tab, "document.getElementById('box').className = 'bar dim'")
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            gate.signal()

            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))

            let box: NodeID = try #require(Self.id("box", in: tab))
            let dom: DOMTree = tab.rootFrame.dom
            #expect(dom[style: box].computed.visual.effects.opacity == 0.3)
            let keys: [AnimationKey] = Array(dom.animations(of: box).keys)
            #expect(keys == [AnimationKey.keyframes("dim", .opacity)])
            #expect(tab.rootFrame.state.runtime.animation.activeCount == 1)
        }
    }

    @Test func anAnimationThatMovesDuringAPassDoesNotJumpBack() async throws {
        try await Self.open("<div id=box class='bar slide'></div><div id=other class=a></div>") { tab, browser in
            for _ in 0..<2 { browser.advanceFrame() }
            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))
            let gate: DispatchSemaphore = Self.holdLane(of: tab)
            Self.run(tab, "document.getElementById('box').className = 'bar slide restyled'")
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            for _ in 0..<6 { browser.advanceFrame() }
            gate.signal()

            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))

            let box: NodeID = try #require(Self.id("box", in: tab))
            let dom: DOMTree = tab.rootFrame.dom
            let animation: StyleAnimation = try #require(dom.animations(of: box).values.first)
            let expected: AnimatedValue? = animation.value(at: tab.frameTime)
            guard case .length(let width)? = expected else {
                Issue.record("no width value")
                return
            }
            let shown: Length? = dom[style: box].computed.box.size.width
            #expect(shown == .px(width), "the animation jumped back to \(String(describing: shown)), not \(width)")
            #expect(width < 400)
        }
    }

    @Test func aPassStylesAwayFromTheMainThread() async throws {
        try await Self.open("<div id=box class=a></div>") { tab, browser in
            let gate: DispatchSemaphore = Self.holdLane(of: tab)
            Self.run(tab, "document.getElementById('box').className = 'b'")
            profiler.reset()
            browser.advanceFrame()
            try #require(tab.rootFrame.isLayoutInFlight)
            let box: NodeID = try #require(Self.id("box", in: tab))
            #expect(tab.rootFrame.dom[style: box].computed.box.size.width == .px(10), "the page was styled before the pass ran")
            gate.signal()

            try #require(await ScriptedSite.wait({ browser.isRenderIdle && !tab.rootFrame.isLayoutInFlight }))

            #expect(tab.rootFrame.dom[style: box].computed.box.size.width == .px(20))
            #expect((profiler.snapshot()["style.visited"]?.count ?? 0) == 0, "the cascade ran on the main thread")
        }
    }

    // MARK: - Helpers

    private static func open(_ body: String, _ check: (BrowserTab, Browser) async throws -> Void) async throws {
        let page: String = "<!doctype html><html><head><style>\(rules)</style></head><body>\(body)</body></html>"
        try await ScriptedSite(files: ["/": page]).open { tab in
            let browser: Browser = try #require(tab.browser)
            try #require(await ScriptedSite.wait({ !tab.isLoading }))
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

    private static func run(_ tab: BrowserTab, _ code: String) {
        tab.rootFrame.js.run(script: "test", code: code)
    }

    private static func id(_ name: String, in tab: BrowserTab) -> NodeID? {
        return treeToList(tab.rootFrame.nodes).first(where: { $0.element?.attributes["id"] == name })?.id
    }
}
