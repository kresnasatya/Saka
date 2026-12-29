import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridItemDisplayTests {
    private func makePage(_ item: String, container: String = "grid") -> LayoutTestPage {
        return LayoutTestPage(
            html: #"<html><body><div id="box">text<span id="x">item</span></div></body></html>"#,
            rules: "html, body { display: block; } #box { display: \(container); } #x { \(item) }"
        )
    }

    private func display(_ page: LayoutTestPage) throws -> LayoutStyle.Display {
        return try #require(page.firstElement(id: "x")).style.computed.layout.display
    }

    // CSS Grid 1 §6.1 and CSS Display 3 §2.7: an item of a grid is blockified.
    @Test(arguments: [
        ("", LayoutStyle.Display.block), ("display: inline", .block), ("display: inline-block", .block), ("display: inline-flex", .flex), ("display: inline-grid", .grid),
        ("display: grid", .grid), ("display: none", .none), ("display: contents", .other("contents")),
    ])
    func itemsBecomeBlocks(item: String, expected: LayoutStyle.Display) throws {
        #expect(try display(makePage(item)) == expected)
    }

    // CSS Flexbox 1 §4: so is an item of a flex box. A box that wraps is still laid out as a block.
    @Test(arguments: [("flex", LayoutStyle.Display.block), ("flex; flex-direction: column", .block), ("flex; flex-direction: column-reverse", .inline), ("flex; flex-wrap: wrap", .inline)])
    func itemsOfARowBecomeBlocks(container: String, expected: LayoutStyle.Display) throws {
        #expect(try display(makePage("", container: container)) == expected)
    }

    @Test(arguments: ["block", "inline"])
    func childrenOfOtherBoxesStayInline(container: String) throws {
        #expect(try display(makePage("", container: container)) == .inline)
    }

    @Test func textAndLineBreaksInAGridAreNotBlocks() throws {
        let page: LayoutTestPage = makePage("")
        let text: DOMRef = try #require(treeToList(page.frame.nodes).first(where: { $0.text?.text == "text" }))
        #expect(text.style.computed.layout.display == .inline)
    }

    @Test func itemsFollowTheirContainer() throws {
        let page: LayoutTestPage = makePage("")
        let box: ElementRef = try #require(page.firstElement(id: "box"))
        for (value, expected) in [("block", LayoutStyle.Display.inline), ("grid", .block), ("none", .inline), ("flex", .block), ("block", .inline), ("grid", .block)] {
            setInlineStyle(box, property: "display", value: value)
            page.frame.setNeedsStyle(box.ref)
            page.frame.render()
            #expect(try display(page) == expected, "display: \(value)")
        }
    }
}
