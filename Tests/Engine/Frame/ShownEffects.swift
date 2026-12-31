import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// MARK: - ShownEffects

@MainActor
struct ShownEffects {
    let tab: BrowserTab

    static func open(_ style: String, _ body: String, inner: (style: String, body: String)? = nil, _ check: (ShownEffects) async throws -> Void) async throws {
        var files: [String: String] = ["/": page(style, body)]
        if let inner: (style: String, body: String) { files["/inner"] = page(inner.style, inner.body) }
        try await ScriptedSite(files: files).open({ (tab: BrowserTab) in
            try #require(await ScriptedSite.wait({ tab.allFrames.count >= files.count && !tab.isLoading }))
            try await check(ShownEffects(tab: tab))
        })
    }

    private static func page(_ style: String, _ body: String) -> String {
        return "<!doctype html><style>.box { height: 40px; background-color: red; } .other { color: blue; } \(style)</style>\(body)"
    }

    func next(_ frames: Int) async throws -> [LayerEffect] {
        return try await nextOfAll(frames).map({ $0.first ?? LayerEffect() })
    }

    func nextOfAll(_ frames: Int) async throws -> [[LayerEffect]] {
        let browser: Browser = try #require(tab.browser)
        var shown: [[LayerEffect]] = []
        for _ in 0..<frames {
            browser.advanceFrame()
            try #require(await ScriptedSite.wait({ browser.isRenderIdle }))
            shown.append(browser.presentedFrame.content.placements.compactMap(\.effect))
        }
        return shown
    }

    func run(_ code: String) {
        tab.rootFrame.js.run(script: "test", code: code)
    }
}
