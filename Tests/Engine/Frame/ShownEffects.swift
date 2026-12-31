import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// MARK: - ShownEffects

@MainActor
struct ShownEffects {
    let tab: BrowserTab

    static func open(_ style: String, _ body: String, _ check: (ShownEffects) async throws -> Void) async throws {
        let page: String = "<!doctype html><style>.box { height: 40px; background-color: red; } .other { color: blue; } \(style)</style>\(body)"
        try await ScriptedSite(files: ["/": page]).open({ (tab: BrowserTab) in try await check(ShownEffects(tab: tab)) })
    }

    func next(_ frames: Int) async throws -> [LayerEffect] {
        let browser: Browser = try #require(tab.browser)
        var shown: [LayerEffect] = []
        for _ in 0..<frames {
            browser.advanceFrame()
            try #require(await ScriptedSite.wait({ browser.isRenderIdle }))
            shown.append(browser.presentedFrame.content.placements.compactMap(\.effect).first ?? LayerEffect())
        }
        return shown
    }

    func run(_ code: String) {
        tab.rootFrame.js.run(script: "test", code: code)
    }
}
