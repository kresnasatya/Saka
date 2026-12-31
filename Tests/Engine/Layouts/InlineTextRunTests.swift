import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct InlineTextRunTests {
    private static let rules: String = "body { display: block; } p { display: block; }"

    @Test func reusedWordsDoNotKeepReplacedInputsAlive() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=p>one two three</p>", rules: Self.rules)
        let paragraph: ElementRef = try #require(page.firstElement(id: "p"))
        let text: NodeID = try #require(paragraph.children.first?.id)
        weak var replaced: LayoutInput? = page.tree.inputs.input(text)
        #expect(replaced != nil)

        profiler.reset()
        Self.setFontSize("30px", of: paragraph, in: page)

        #expect(profiler.snapshot()["layout.inline.items.reused"] != nil)
        #expect(page.tree.inputs.input(text)?.style.font.size == 30)
        #expect(replaced == nil)
    }

    @Test func anAbbreviationFollowsItsFont() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=p><abbr id=a>aB cd</abbr></p>", rules: Self.rules)
        let paragraph: ElementRef = try #require(page.firstElement(id: "p"))

        Self.setFontSize("30px", of: paragraph, in: page)

        let fresh: LayoutTestPage = LayoutTestPage(html: "<p id=p style='font-size: 30px'><abbr id=a>aB cd</abbr></p>", rules: Self.rules)
        #expect(renderSignature(page.frame) == renderSignature(fresh.frame))
        expectIncrementalMatchesFull(page)
    }

    // MARK: - Helpers

    private static func setFontSize(_ size: String, of element: ElementRef, in page: LayoutTestPage) {
        page.frame.dom.setAttribute("style", "font-size: \(size)", of: element.ref.id)
        page.frame.setNeedsStyleSubtree(element.ref)
        page.frame.render()
    }
}
