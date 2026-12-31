import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ReplaceDuringLayoutTests {
    @Test func aDocumentThatReplacesOneBeingLaidOutGetsItsOwnLayout() async throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()

        page.frame.replaceDOM(HTMLParser(body: "<p>new</p>").parse())
        page.frame.runAnimationFrame()
        #expect(await ScriptedSite.wait({ !page.frame.isLayoutInFlight }))

        #expect(Self.words(in: page.frame) == ["new"], "the new document was not laid out")
        #expect(page.frame.installedLayoutSize.width == 400)
        #expect(browser.usesAsyncLayout)
    }

    @Test func aPassOfTheOldDocumentDoesNotReplaceTheNewLayout() async throws {
        let (page, browser): (LayoutTestPage, Browser) = try Self.pageDuringAPass()

        page.frame.replaceDOM(HTMLParser(body: "<p>new</p>").parse())
        page.frame.settleLayout()
        #expect(Self.words(in: page.frame) == ["new"])
        try await Task.sleep(for: .milliseconds(200))

        #expect(Self.words(in: page.frame) == ["new"], "the pass of the old document was installed")
        #expect(browser.usesAsyncLayout)
    }

    // MARK: - Helpers

    private static func pageDuringAPass() throws -> (LayoutTestPage, Browser) {
        let html: String = (0..<40).map({ "<p>Paragraph \($0) has words that wrap.</p>" }).joined()
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "body { display: block; } p { display: block; }")
        let browser: Browser = Browser()
        browser.usesAsyncLayout = true
        page.tab.browser = browser
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.tab.resize(width: 400, height: 600)
        page.frame.runAnimationFrame()
        try #require(page.frame.isLayoutInFlight)
        return (page, browser)
    }

    private static func words(in frame: Frame) -> [String] {
        guard let tree: LayoutTree = frame.document else { return [] }
        return treeToList(tree, tree.rootID).filter({ tree.isText($0) }).map({ tree.textString($0) })
    }
}
