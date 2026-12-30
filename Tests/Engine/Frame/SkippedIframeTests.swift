import Testing

@testable import Engine
@testable import TestSupport

// CSS Containment 2 §4
@Suite(.serialized)
@MainActor
struct SkippedIframeTests {
    @Test(arguments: ["f.style.contentVisibility = 'hidden'", "f.parentNode.style.cssText = 'display: block; height: 200px; content-visibility: hidden'"])
    func thePageInsideGetsNoMouseAndNoFocus(code: String) async throws {
        try await IframePage.open(.sameOrigin, attributes: "width=200 height=100", files: ["/inner": "<html><body><button id=go>go</button></body></html>"]) { page in
            let frame: Frame = page.tab.rootFrame
            page.tab.browser?.advanceFrame()
            page.outer.run(script: "test", code: "var r = f.getBoundingClientRect();")
            let x: Double = try #require(page.outer.evaluate("r.left + 20"))
            let y: Double = try #require(page.outer.evaluate("r.top + 20"))
            let place: Point = Point(x: x, y: y)
            #expect(frame.pointerTarget(at: place)?.frame === page.child)
            #expect(focusOrder(of: frame).contains(where: { $0.frame == page.child.links.id }))
            page.outer.run(script: "test", code: code + "; f.getBoundingClientRect();")
            #expect(frame.pointerTarget(at: place)?.frame === frame)
            #expect(!focusOrder(of: frame).contains(where: { $0.frame == page.child.links.id }))
        }
    }
}
