import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DetachedAnimationTests {
    @Test func onlyConnectedNodesAdvance() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=a>one</p><p id=b>two</p>", rules: "body, p { display: block; }")
        let shown: ElementRef = try #require(page.firstElement(id: "a"))
        let loose: ElementRef = try #require(page.firstElement(id: "b"))
        for element: ElementRef in [shown, loose] {
            page.frame.addAnimation(NumericAnimation(
                animatedProperty: .opacity, oldValue: 1, newValue: 0, timing: FrameTiming(totalFrames: 60, easing: .linear)
            ), to: element.ref)
        }
        page.frame.dom.remove(loose.ref.id, from: try #require(page.frame.dom.parent(of: loose.ref.id)))
        page.frame.setNeedsRender()
        page.frame.render()
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))

        page.frame.runAnimationFrame()

        #expect(shown.style.computed.visual.effects.opacity < 1)
        #expect(loose.style.computed.visual.effects.opacity == 1)
        #expect(loose.ref.animations.count == 1)
    }
}
