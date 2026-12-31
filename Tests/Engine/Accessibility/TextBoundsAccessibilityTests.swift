import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TextBoundsAccessibilityTests {
    @Test(arguments: [("800px", 1), ("60px", 2)])
    func aTextCoversAllItsLines(width: String, lines: Int) throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<p id=p>one two three four</p><p>other</p>", rules: "body, p { display: block; } p { width: \(width); }"
        )
        let paragraph: ElementRef = try #require(page.firstElement(id: "p"))
        let text: NodeID = try #require(paragraph.children.first?.id)
        #expect(page.lineIDs(in: paragraph).count >= lines)

        let bounds: Rect = try #require(Self.bounds(of: "one two three four", under: page.frame.nodes))

        #expect(bounds == Self.union(of: text, in: page.tree))
        #expect(bounds == AccessibilityNode(node: page.ref(of: text)).bounds)
    }

    @Test func aTextInAnIframeUsesTheLinesOfTheIframe() async throws {
        try await IframePage.open(.sameOrigin) { page in
            for _ in 0..<3 { page.tab.browser?.advanceFrame() }
            let bounds: Rect = try #require(Self.bounds(of: "inner text", under: page.tab.rootFrame.nodes))
            let text: DOMRef = try #require(treeToList(page.child.nodes).first(where: { $0.text?.text == "inner text" }))
            #expect(bounds == Self.union(of: text.id, in: try #require(page.child.document)))
        }
    }

    // MARK: - Helpers

    private static func bounds(of text: String, under node: DOMRef) -> Rect? {
        let root: AccessibilityNode = AccessibilityNode(node: node)
        root.build()
        return treeToList(root).first(where: { $0.role == "StaticText" && $0.text == text })?.bounds
    }

    private static func union(of text: NodeID, in tree: LayoutTree) -> Rect? {
        var result: Rect? = nil
        for box: InlineBox in InlineBoxIndex(tree).boxes(of: text) {
            let left: CGFloat = box.geometry.x
            let top: CGFloat = box.geometry.y
            let rect: Rect = Rect(left: left, top: top, right: left + box.geometry.width, bottom: top + box.text.font.linespace)
            result = result?.union(rect) ?? rect
        }
        return result
    }
}
