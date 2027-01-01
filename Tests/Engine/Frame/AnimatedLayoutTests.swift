import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AnimatedLayoutTests {
    private let page: LayoutTestPage = LayoutTestPage(
        html: "<p id=p>one two three four five</p>",
        rules: "html { width: 600px; } body { display: block; } p { display: block; width: 300px; }"
    )

    @Test func aGrowingFontRebuildsTheText() throws {
        let p: ElementRef = try #require(page.firstElement(id: "p"))
        let before: CGFloat = page.tree.height(try #require(page.lineIDs(in: p).first))
        animate(linearAnimation(.fontSize, from: .length(14), to: .length(28)), frames: 40)

        #expect(page.tree.height(try #require(page.lineIDs(in: p).first)) > before)
        #expect((profiler.snapshot()["layout.rebuilt"]?.count ?? 0) > 0)
        #expect((profiler.snapshot()["layout.animation.fallback"]?.count ?? 0) == 0)
    }

    @Test func aFadeDoesNotRebuildTheLayout() {
        animate(linearAnimation(.opacity, from: .number(1), to: .number(0.5)), frames: 1)
        #expect(profiler.snapshot()["layout.rebuilt"] == nil)
        #expect(page.ref(of: page.node("p")).style.computed.visual.effects.opacity < 1)
    }

    @Test func aTransformDoesNotRebuildTheLayout() {
        animate(linearAnimation(.transform, from: .transform(.zero), to: .transform(Point(x: 20, y: 0))), frames: 1)
        #expect(profiler.snapshot()["layout.rebuilt"] == nil)
        #expect(page.ref(of: page.node("p")).style.computed.visual.effects.translation != nil)
    }

    // MARK: - Helpers

    private func animate(_ animation: StyleAnimation, frames: Int) {
        page.frame.addAnimation(animation, to: page.ref(of: page.node("p")))
        page.frame.setNeedsRender()
        page.frame.render()
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        profiler.reset()
        for _ in 0..<frames { page.frame.runAnimationFrame() }
    }
}
