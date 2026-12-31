import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct KeyframeFadeTests {
    private static let style: String = """
        .fades { animation: 1s linear infinite alternate fade; }
        @keyframes fade { from { opacity: 1; } to { opacity: 0.2; } }
        """

    @Test func aFadeThatStartsWithThePageIsShown() async throws {
        try await ShownEffects.open(Self.style, #"<div class="box fades"></div>"#) { (page: ShownEffects) in
            let shown: [Double] = try await page.next(12).map(\.opacity)
            #expect(isFading(shown), "\(shown)")
        }
    }

    @Test func aFadeThatStartsOnAPaintedPageIsShown() async throws {
        try await ShownEffects.open(Self.style, #"<div class="box" id="box"></div>"#) { (page: ShownEffects) in
            let before: [Double] = try await page.next(3).map(\.opacity)
            #expect(before.allSatisfy({ $0 == 1 }))

            page.run("document.getElementById('box').className = 'box fades'")
            let shown: [Double] = try await page.next(12).map(\.opacity)
            #expect(isFading(shown), "\(shown)")
        }
    }

    @Test func aFadePaintsOnlyWhenItStarts() async throws {
        try await ShownEffects.open(Self.style, #"<div class="box fades"></div>"#) { (page: ShownEffects) in
            _ = try await page.next(3)
            let painted: UInt = page.tab.rootFrame.state.display.paint.revision
            _ = try await page.next(10)
            #expect(page.tab.rootFrame.state.display.paint.revision == painted)
        }
    }

    @Test func aFadeDoesNotJumpWhenItsElementIsStyledAgain() async throws {
        try await ShownEffects.open(Self.style, #"<div class="box fades" id="box"></div>"#) { (page: ShownEffects) in
            let before: [LayerEffect] = try await page.next(6)
            page.run("document.getElementById('box').className = 'box fades other'")
            let shown: [Double] = try await (before.suffix(3) + page.next(5)).map(\.opacity)
            #expect(isFading(shown), "\(shown)")
        }
    }

    private func isFading(_ shown: [Double]) -> Bool {
        let last: ArraySlice<Double> = shown.suffix(8)
        return zip(last, last.dropFirst()).allSatisfy({ $0 > $1 }) && (last.last ?? 1) < 0.95
    }
}
