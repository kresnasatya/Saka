import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct KeyframeTransformTests {
    private static let slides: String = ".slides { animation: 1s linear infinite alternate slide; }"

    @Test(arguments: ["transform: translate(0px, 0px)", "transform: none"])
    func aTransformThatStartsWithThePageIsShown(from: String) async throws {
        try await ShownEffects.open(
            "\(Self.slides) @keyframes slide { from { \(from); } to { transform: translate(120px, 60px); } }",
            #"<div class="box slides"></div>"#
        ) { (page: ShownEffects) in
            let shown: [Point] = try await page.next(12).map(\.translation)
            #expect(isMoving(shown), "\(shown)")
            #expect(shown.allSatisfy({ abs($0.x - 2 * $0.y) < 0.001 }))
        }
    }

    @Test func aFadeAndATransformInOneAnimationBothRun() async throws {
        try await ShownEffects.open(
            Self.slides + "@keyframes slide { from { opacity: 0.1; transform: translate(0px, 0px); } to { opacity: 0.9; transform: translate(120px, 0px); } }",
            #"<div class="box slides"></div>"#
        ) { (page: ShownEffects) in
            let shown: [LayerEffect] = try await page.next(12)
            #expect(isMoving(shown.map(\.translation)), "\(shown.map(\.translation))")
            #expect(isMoving(shown.map({ Point(x: $0.opacity * 100, y: 0) })), "\(shown.map(\.opacity))")
        }
    }

    @Test func aMovingElementDoesNotJumpWhenItIsStyledAgain() async throws {
        try await ShownEffects.open(
            Self.slides + "@keyframes slide { from { transform: none; } to { transform: translate(120px, 0px); } }",
            #"<div class="box slides" id="box"></div>"#
        ) { (page: ShownEffects) in
            let before: [LayerEffect] = try await page.next(6)
            page.run("document.getElementById('box').className = 'box slides other'")
            let shown: [Point] = try await (before.suffix(3) + page.next(5)).map(\.translation)
            #expect(isMoving(shown), "\(shown)")
        }
    }

    // CSS Transforms 1 §2: an element with a transform is the containing block of what is placed inside it.
    @Test func aPositionedChildIsPlacedInTheMovingElement() async throws {
        try await ShownEffects.open(
            Self.slides + """
                @keyframes slide { from { transform: none; } to { transform: translate(120px, 0px); } }
                .above { height: 200px; } #child { position: absolute; top: 5px; height: 10px; width: 10px; }
                """,
            #"<div class="above"></div><div class="box slides" id="box"><div id="child"></div></div>"#
        ) { (page: ShownEffects) in
            _ = try await page.next(4)
            let frame: Frame = page.tab.rootFrame
            let tree: LayoutTree = try #require(frame.document)
            let box: LayoutID = try #require(frame.dom.element(withID: "box", in: frame.dom.root).flatMap({ tree.primaryLayout(for: $0) }))
            let child: LayoutID = try #require(frame.dom.element(withID: "child", in: frame.dom.root).flatMap({ tree.primaryLayout(for: $0) }))
            #expect(tree.selfRect(child).top == tree.selfRect(box).top + 5)
        }
    }

    private func isMoving(_ shown: [Point]) -> Bool {
        let last: ArraySlice<Point> = shown.suffix(8)
        return zip(last, last.dropFirst()).allSatisfy({ $0.x < $1.x })
    }
}
