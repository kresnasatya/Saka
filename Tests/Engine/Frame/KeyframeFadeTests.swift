import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct KeyframeFadeTests {
    private static let style: String = """
        <style>.box { height: 40px; background-color: red; }
        .fades { animation: 1s linear infinite alternate fade; }
        @keyframes fade { from { opacity: 1; } to { opacity: 0.2; } }</style>
        """

    @Test func aFadeThatStartsWithThePageIsShown() async throws {
        try await open(#"<div class="box fades"></div>"#) { (tab: BrowserTab) in
            let shown: [Double] = try await fade(in: tab, frames: 12)
            #expect(isFading(shown), "\(shown)")
        }
    }

    @Test func aFadeThatStartsOnAPaintedPageIsShown() async throws {
        try await open(#"<div class="box" id="box"></div>"#) { (tab: BrowserTab) in
            let before: [Double] = try await fade(in: tab, frames: 3)
            #expect(before.allSatisfy({ $0 == 1 }))

            tab.rootFrame.js.run(script: "test", code: "document.getElementById('box').className = 'box fades'")
            let shown: [Double] = try await fade(in: tab, frames: 12)
            #expect(isFading(shown), "\(shown)")
        }
    }

    @Test func aFadePaintsOnlyWhenItStarts() async throws {
        try await open(#"<div class="box fades"></div>"#) { (tab: BrowserTab) in
            _ = try await fade(in: tab, frames: 3)
            let painted: UInt = tab.rootFrame.state.display.paint.revision
            _ = try await fade(in: tab, frames: 10)
            #expect(tab.rootFrame.state.display.paint.revision == painted)
        }
    }

    private func open(_ body: String, _ check: (BrowserTab) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": "<!doctype html>" + Self.style + body]).open(check)
    }

    private func fade(in tab: BrowserTab, frames: Int) async throws -> [Double] {
        let browser: Browser = try #require(tab.browser)
        var shown: [Double] = []
        for _ in 0..<frames {
            browser.advanceFrame()
            try #require(await ScriptedSite.wait({ browser.isRenderIdle }))
            shown.append(browser.presentedFrame.content.placements.compactMap({ $0.effect?.opacity }).min() ?? 1)
        }
        return shown
    }

    private func isFading(_ shown: [Double]) -> Bool {
        let last: ArraySlice<Double> = shown.suffix(8)
        return zip(last, last.dropFirst()).allSatisfy({ $0 > $1 }) && (last.last ?? 1) < 0.95
    }
}
