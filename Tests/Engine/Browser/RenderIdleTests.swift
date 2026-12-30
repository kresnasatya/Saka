import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct RenderIdleTests {
    @Test func aFrameThatLooksTheSameLeavesNothingToDraw() async throws {
        try await ScriptedSite(files: ["/": "<html><body><input id=i></body></html>"]).open { tab in
            let browser: Browser = try #require(tab.browser)
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('i').focus();")
            for _: Int in 0..<3 {
                tab.type("a")
                for _: Int in 0..<3 {
                    browser.advanceFrame()
                    #expect(await ScriptedSite.wait({ browser.isRenderIdle }))
                }
            }
        }
    }
}
