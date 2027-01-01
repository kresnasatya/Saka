import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ResizeBesideOtherPagesTests {
    private static let rules: String = "body { display: block; } p { display: block; }"

    @Test func aStyleChangeInAnotherPageDoesNotHoldUpPainting() async throws {
        let other: LayoutTestPage = LayoutTestPage(html: "<p>other</p>", rules: Self.rules)
        try await withResizingPage(before: { _ in try Self.recolor(other) }) { page in
            #expect(!page.frame.layoutBlocksPaint)
        }
    }

    @Test func aStyleChangeInThePageItselfDoes() async throws {
        try await withResizingPage(before: { page in try Self.recolor(page) }) { page in
            #expect(page.frame.layoutBlocksPaint)
        }
    }

    // MARK: - Helpers

    private static func recolor(_ page: LayoutTestPage) throws {
        let paragraph: ElementRef = try #require(page.firstElement(tag: "p"))
        paragraph.dom.mutateStyle(of: paragraph.id, { $0.text.color = BrowserColor(cssName: "blue") })
    }

    private func withResizingPage(
        before: (LayoutTestPage) throws -> Void, _ check: (LayoutTestPage) throws -> Void
    ) async throws {
        let path: String = NSTemporaryDirectory() + "beside-\(UUID().uuidString).trace"
        defer { try? FileManager.default.removeItem(atPath: path) }
        let page: LayoutTestPage = LayoutTestPage(html: "<p>some words that wrap</p>", rules: Self.rules)
        let browser: Browser = Browser(tracePath: path)
        browser.usesAsyncLayout = true
        page.tab.browser = browser
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.clearPaintRequest()

        try before(page)
        page.tab.resize(width: 400, height: 600)
        page.frame.runAnimationFrame()
        try #require(page.frame.isLayoutInFlight)
        try check(page)
        #expect(await ScriptedSite.wait({ !page.frame.isLayoutInFlight }))
    }
}
