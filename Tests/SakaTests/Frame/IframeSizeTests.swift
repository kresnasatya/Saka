import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct IframeSizeTests {
    @Test func aFrameThatLoadsAfterTheLayoutGetsItsSize() async throws {
        let html: String = "<html><body><iframe id=\"f\" width=\"240\" height=\"90\" src=\"/inner\"></iframe></body></html>"
        try await ScriptedSite(files: ["/": html, "/inner": IframePage.inner]).open { tab in
            tab.browser?.advanceFrame()
            #expect(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading }))
            tab.browser?.advanceFrame()
            let child: Frame = try #require(tab.allFrames.first(where: { $0.links.element != nil }))
            #expect(Size(width: child.frameWidth, height: child.frameHeight) == Size(width: 240, height: 90))
        }
    }
}
