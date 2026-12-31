import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct SmoothScrollTests {
    private static func makeFrame() -> Frame {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<div></div>",
            rules: "html, body, div { display: block; } div { height: 5000px; }"
        )
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page.frame
    }

    private static func target(of frame: Frame) throws -> CGFloat {
        var tween: ScrollTween = try #require(frame.state.runtime.animation.tween)
        let end: CGFloat? = tween.nextValue(now: Date.distantFuture)
        return try #require(end)
    }

    // MARK: - While a scroll is running

    @Test func scrollingDownAgainMovesTheTarget() throws {
        let frame: Frame = Self.makeFrame()
        frame.state.runtime.animation.tween = ScrollTween(from: 0, to: 100)

        frame.scrollDown()
        frame.scrollDown()

        #expect(abs(try Self.target(of: frame) - (100 + 2 * Frame.scrollStep)) < 0.001)
    }

    @Test func scrollingUpAgainMovesTheTarget() throws {
        let frame: Frame = Self.makeFrame()
        frame.state.runtime.animation.tween = ScrollTween(from: 500, to: 400)

        frame.scrollUp()
        frame.scrollUp()

        #expect(abs(try Self.target(of: frame) - (400 - 2 * Frame.scrollStep)) < 0.001)
    }

    @Test func theTargetStaysInsideThePage() throws {
        let frame: Frame = Self.makeFrame()
        let bottom: CGFloat = frame.maxScroll
        try #require(bottom > Frame.scrollStep)

        frame.state.runtime.animation.tween = ScrollTween(from: 0, to: bottom - 1)
        frame.scrollDown()
        #expect(abs(try Self.target(of: frame) - bottom) < 0.001)

        frame.state.runtime.animation.tween = ScrollTween(from: 10, to: 1)
        frame.scrollUp()
        #expect(abs(try Self.target(of: frame)) < 0.001)
    }

    // MARK: - The end of a scroll

    @Test func aFinishedScrollLandsOnItsTargetAndGoesAway() {
        let frame: Frame = Self.makeFrame()
        frame.state.runtime.animation.tween = ScrollTween(from: 0, to: 100, now: Date(timeIntervalSinceNow: -1))

        frame.runAnimationFrame()
        #expect(abs(frame.scroll - 100) < 0.001)

        frame.runAnimationFrame()
        #expect(frame.state.runtime.animation.tween == nil)
        #expect(abs(frame.scroll - 100) < 0.001)
    }
}
