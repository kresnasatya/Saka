import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
struct DeepNestingLayoutTests {
    @Test func backgroundLayoutFinishesShallowPages() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.blocks, depth: 5)
            try await Self.layOutInBackground(.grids, depth: 5)
            try await Self.layOutInBackground(.floats, depth: 5)
        }
    }

    @Test func backgroundLayoutFinishesThirtyNestedDivs() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.blocks, depth: 30)
        }
    }

    @Test func backgroundLayoutFinishesThirtyNestedGrids() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.grids, depth: 30)
        }
    }

    @Test func backgroundLayoutFinishesThirtyNestedFloats() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.floats, depth: 30)
        }
    }

    // MARK: - Helpers

    private enum Nesting: String {
        case blocks = "<div>"
        case grids = "<div class=\"grid\">"
        case floats = "text <div class=\"float\">"
    }

    @MainActor
    private static func nestedPage(_ nesting: Nesting, depth: Int) throws -> LayoutTestPage {
        let opening: String = String(repeating: nesting.rawValue, count: depth)
        let closing: String = String(repeating: "</div>", count: depth)
        let page: LayoutTestPage = LayoutTestPage(
            html: "<html><body>\(opening)<div id=\"innermost\">text</div>\(closing)</body></html>",
            rules: "html, body, div { display: block; } .grid { display: grid; } .float { float: left; }"
        )
        var ancestors: Int = 0
        var current: LayoutID? = page.tree.parentID(of: try innermostBox(page))
        while let id: LayoutID = current {
            ancestors += 1
            current = page.tree.parentID(of: id)
        }
        try #require(ancestors > depth)
        return page
    }

    @MainActor
    private static func innermostBox(_ page: LayoutTestPage) throws -> LayoutID {
        let element: ElementRef = try #require(page.firstElement(id: "innermost"))
        return try #require(element.ref.layoutID)
    }

    @MainActor
    private static func layOutInBackground(_ nesting: Nesting, depth: Int) async throws {
        let page: LayoutTestPage = try nestedPage(nesting, depth: depth)
        let expected: Rect = page.tree.selfRect(try innermostBox(page))
        let browser: Browser = Browser(tracePath: NSTemporaryDirectory() + "nesting-\(UUID().uuidString).trace")
        browser.usesAsyncLayout = true
        defer { browser.stopAnimationTimer() }
        page.tab.browser = browser

        page.frame.setLayoutTree(nil)
        page.frame.setNeedsLayout()
        page.frame.render()
        try #require(page.frame.isLayoutInFlight)
        try #require(await ScriptedSite.wait({ !page.frame.isLayoutInFlight }))

        let actual: Rect = page.tree.selfRect(try innermostBox(page))
        #expect(actual == expected)
    }
}
