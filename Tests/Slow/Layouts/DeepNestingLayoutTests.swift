import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
struct DeepNestingLayoutTests {
    @Test func backgroundLayoutFinishesShallowPages() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.blocks, depth: 5)
            try await Self.layOutInBackground(.grids, depth: 5)
            try await Self.layOutInBackground(.rows, depth: 5)
            try await Self.layOutInBackground(.floats, depth: 5)
            try await Self.measureInBackground(.blocks, depth: 5)
            try await Self.measureInBackground(.grids, depth: 5)
            try await Self.measureInBackground(.rows, depth: 5)
        }
    }

    @Test func backgroundLayoutFinishesThirtyNestedDivs() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.blocks, depth: 30)
        }
    }

    @Test func backgroundLayoutFinishesAThousandNestedDivs() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.blocks, depth: 1000)
        }
    }

    @Test func aDeepPartCanBeSweptAway() async {
        await #expect(processExitsWith: .success) { await Self.sweepDeepPart(depth: 5000) }
    }

    @Test func aDeepPartCanBeRemoved() async {
        await #expect(processExitsWith: .success) { await Self.removeDeepPart(depth: 5000) }
    }

    @Test func backgroundLayoutFinishesThirtyNestedGrids() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.grids, depth: 30)
        }
    }

    @Test func backgroundLayoutFinishesThreeHundredNestedGrids() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.grids, depth: 300)
        }
    }

    @Test func backgroundLayoutFinishesThreeHundredNestedFlexBoxes() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.rows, depth: 300)
        }
    }

    @Test func intrinsicWidthsFinishAHundredNestedFlexBoxes() async {
        await #expect(processExitsWith: .success) {
            try await Self.measureInBackground(.rows, depth: 100)
        }
    }

    @Test func backgroundLayoutFinishesThirtyNestedFloats() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.floats, depth: 30)
        }
    }

    @Test func backgroundLayoutFinishesThreeHundredNestedFloats() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.floats, depth: 300)
        }
    }

    @Test func backgroundLayoutFinishesThreeHundredNestedInlineBlocks() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(.inlineBoxes, depth: 300)
        }
    }

    @Test func intrinsicWidthsFinishAThousandNestedInlineBlocks() async {
        await #expect(processExitsWith: .success) {
            try await Self.measureInBackground(.inlineBoxes, depth: 1000)
        }
    }

    @Test func backgroundLayoutFinishesAThousandElementsInAButton() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(Self.buttonPage(depth: 1000))
        }
    }

    @Test func backgroundLayoutFinishesAThousandNestedSpans() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(Self.spanPage("<p id=\"innermost\">", "text", "</p>", depth: 1000))
        }
    }

    @Test func backgroundLayoutFinishesAThousandSpansAroundABlock() async {
        await #expect(processExitsWith: .success) {
            try await Self.layOutInBackground(Self.spanPage("", "<div id=\"innermost\">text</div>", "", depth: 1000))
        }
    }

    @Test func aGrowingFloatReachesABlockAThousandLevelsDown() async {
        await #expect(processExitsWith: .success) {
            try await Self.growFloatInBackground(depth: 1000)
        }
    }

    @Test func intrinsicWidthsFinishAThousandNestedSpans() async {
        await #expect(processExitsWith: .success) {
            try await Self.measureInBackground(Self.spanPage("", "text", "", depth: 1000))
        }
    }

    @Test func intrinsicWidthsFinishAHundredNestedDivs() async {
        await #expect(processExitsWith: .success) {
            try await Self.measureInBackground(.blocks, depth: 100)
        }
    }

    @Test func intrinsicWidthsFinishAHundredNestedGrids() async {
        await #expect(processExitsWith: .success) {
            try await Self.measureInBackground(.grids, depth: 100)
        }
    }

    @Test func aChainOfFiveThousandAbsoluteBoxesIsLaidOut() async {
        await #expect(processExitsWith: .success) { try await Self.layOutAbsoluteChain(depth: 5000) }
    }

    // MARK: - Helpers

    @MainActor
    private static func layOutAbsoluteChain(depth: Int) throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<html><body>" + String(repeating: "<div>", count: depth) + "<div id=\"last\"></div></body></html>",
            rules: "html, body, div { display: block; } div { position: absolute; left: 1px; top: 1px; }"
        )
        let last: LayoutID = try #require(page.firstElement(id: "last")?.ref.layoutID)
        #expect(page.tree.x(last) == CGFloat(depth + 1))
        #expect(page.tree.y(last) == CGFloat(depth + 1))
    }

    @MainActor
    private static func nestedTree(depth: Int) -> (tree: LayoutTree, outermost: LayoutID) {
        var tree: LayoutTree = LayoutTree(dom: DOMTree())
        var chain: [LayoutID] = [tree.rootID]
        for _ in 0..<depth {
            let parent: LayoutID = chain[chain.count - 1]
            let id: LayoutID = tree.append(kind: .block(BlockData()), dom: tree.domID(of: tree.rootID), parent: parent, previous: nil)
            tree.setChildren([id], of: parent)
            chain.append(id)
        }
        return (tree, chain[1])
    }

    @MainActor
    private static func sweepDeepPart(depth: Int) {
        var (tree, _): (LayoutTree, LayoutID) = nestedTree(depth: depth)
        tree.setChildren([], of: tree.rootID)
        var removed: Set<LayoutID> = []
        withStackUsed(mostOfTheStack, { removed = tree.sweepUnreachable() })
        #expect(removed.count == depth)
        #expect(tree.liveIDs == [tree.rootID])
    }

    @MainActor
    private static func removeDeepPart(depth: Int) {
        var (tree, outermost): (LayoutTree, LayoutID) = nestedTree(depth: depth)
        withStackUsed(mostOfTheStack, { tree.removeSubtree(outermost) })
        #expect(tree.liveIDs == [tree.rootID])
    }

    private enum Nesting: String {
        case blocks = "<div>"
        case grids = "<div class=\"grid\">"
        case rows = "<div class=\"row\">"
        case floats = "text <div class=\"float\">"
        case inlineBoxes = "text <div class=\"inline\">"
    }

    @MainActor
    private static func nestedPage(_ nesting: Nesting, depth: Int) throws -> LayoutTestPage {
        let opening: String = String(repeating: nesting.rawValue, count: depth)
        let closing: String = String(repeating: "</div>", count: depth)
        let page: LayoutTestPage = LayoutTestPage(
            html: "<html><body>\(opening)<div id=\"innermost\">text</div>\(closing)</body></html>",
            rules: "html, body, div { display: block; } .grid { display: grid; } .row { display: flex; } .float { float: left; } .inline { display: inline-block; }"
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
    private static func buttonPage(depth: Int) -> LayoutTestPage {
        return spanPage("<button id=\"innermost\">", "text", "</button>", depth: depth)
    }

    @MainActor
    private static func spanPage(_ before: String, _ content: String, _ after: String, depth: Int) -> LayoutTestPage {
        let opening: String = String(repeating: "<span>", count: depth)
        let closing: String = String(repeating: "</span>", count: depth)
        return LayoutTestPage(
            html: "<html><body>\(before)\(opening)\(content)\(closing)\(after)</body></html>",
            rules: "html, body, div, p { display: block; }"
        )
    }

    @MainActor
    private static func innermostBox(_ page: LayoutTestPage) throws -> LayoutID {
        let element: ElementRef = try #require(page.firstElement(id: "innermost"))
        return try #require(element.ref.layoutID)
    }

    @MainActor
    private static func layOutInBackground(_ nesting: Nesting, depth: Int) async throws {
        try await layOutInBackground(try nestedPage(nesting, depth: depth))
    }

    @MainActor
    private static func layOutInBackground(_ page: LayoutTestPage) async throws {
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

    @MainActor
    private static func growFloatInBackground(depth: Int) async throws {
        let opening: String = String(repeating: "<div>", count: depth)
        let closing: String = String(repeating: "</div>", count: depth)
        let page: LayoutTestPage = LayoutTestPage(
            html: "<html><body><div id=\"float\"></div>\(opening)<p id=\"tall\"></p><p id=\"innermost\">text</p>\(closing)</body></html>",
            rules: "html, body, div, p { display: block; } #float { float: left; width: 50px; height: 10px; } #tall { height: 40px; }"
        )
        let innermost: ElementRef = try #require(page.firstElement(id: "innermost"))
        let line: LayoutID = try #require(page.lineIDs(in: innermost).first)
        let start: CGFloat = page.tree.x(line)
        let browser: Browser = Browser(tracePath: NSTemporaryDirectory() + "nesting-\(UUID().uuidString).trace")
        browser.usesAsyncLayout = true
        defer { browser.stopAnimationTimer() }
        page.tab.browser = browser

        let float: ElementRef = try #require(page.firstElement(id: "float"))
        setInlineStyle(float, property: "height", value: "100px")
        page.frame.setNeedsStyle(float.ref)
        page.frame.render()
        try #require(page.frame.isLayoutInFlight)
        try #require(await ScriptedSite.wait({ !page.frame.isLayoutInFlight }))

        let moved: LayoutID = try #require(page.lineIDs(in: innermost).first)
        #expect(page.tree.x(moved) == start + 50)
    }

    @MainActor
    private static func measureInBackground(_ nesting: Nesting, depth: Int) async throws {
        try await measureInBackground(try nestedPage(nesting, depth: depth))
    }

    @MainActor
    private static func measureInBackground(_ page: LayoutTestPage) async throws {
        let tree: LayoutTree = page.tree
        let body: NodeID = try #require(page.firstElement(tag: "body")).ref.id
        let expected: IntrinsicWidths = tree.intrinsicWidths(of: tree.domView(body), zoom: 1, available: 500)
        let actual: IntrinsicWidths = await Task.detached(operation: { () -> IntrinsicWidths in
            tree.intrinsicWidths(of: tree.domView(body), zoom: 1, available: 500)
        }).value
        #expect(expected.maxContent > 0)
        #expect(actual.minContent == expected.minContent)
        #expect(actual.maxContent == expected.maxContent)
    }
}
