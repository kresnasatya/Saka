import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FocusScrollTests {
    private static let html: String = """
        <html><head><style>body { margin: 0 } div { height: 100px } .grown { height: 5000px }</style></head>
        <body><div id=space></div><input id=field><p>marker</p><div class=grown></div></body></html>
        """

    @Test(arguments: [false, true])
    func theFocusIsScrolledToWhereTheNewLayoutPutsIt(isAsync: Bool) async throws {
        try await open(isAsync: isAsync) { tab in
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('space').className = 'grown'; document.getElementById('field').focus();")
            try await settle(tab)
            #expect(tab.rootFrame.scroll > 4000 && tab.rootFrame.scroll < 5000)
            #expect(tab.rootFrame.displayList.contains(where: { (op: DisplayOp) -> Bool in
                guard case .text(let text, _, _, _) = op else { return false }
                return text.contains("marker")
            }))
        }
    }

    @Test func aFocusThatIsGoneBeforeTheLayoutIsDoneMovesNothing() async throws {
        try await open(isAsync: true) { tab in
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('space').className = 'grown'; document.getElementById('field').focus();")
            tab.browser?.advanceFrame()
            tab.rootFrame.blur()
            try await settle(tab)
            #expect(tab.rootFrame.scroll == 0)
        }
    }

    private func open(isAsync: Bool, _ check: (BrowserTab) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": Self.html]).open { tab in
            tab.rootFrame.settleLayout()
            tab.browser?.usesAsyncLayout = isAsync
            try await check(tab)
        }
    }

    private func settle(_ tab: BrowserTab) async throws {
        for _ in 0..<3 {
            tab.browser?.advanceFrame()
            try #require(await ScriptedSite.wait({ !tab.rootFrame.isLayoutInFlight }))
        }
    }
}
