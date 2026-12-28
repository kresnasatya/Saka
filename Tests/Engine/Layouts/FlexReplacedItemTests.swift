import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexReplacedItemTests {
    private func page(_ content: String, _ css: String) -> GridPage {
        return GridPage(content, css: "html, body, div { margin: 0; padding: 0; } input, button, iframe { padding: 0; border: 0; } #a { width: 50px; height: 20px; flex-shrink: 0; } \(css)", box: "display: flex;")
    }

    private func across(_ page: GridPage, _ id: String) -> [String] {
        let parts: [String] = page.rect(id).split(separator: " ").map({ String($0) })
        return [parts[0], parts[2]]
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    // CSS Flexbox 1 §9.7: the row decides the width of a replaced element too.
    @Test(arguments: ["<input id=\"x\">", "<button id=\"x\">Go</button>", "<img id=\"x\" width=\"40\" height=\"20\">", "<iframe id=\"x\" width=\"40\" height=\"20\"></iframe>"])
    func aGrowingElementTakesTheRest(html: String) {
        let page: GridPage = page("<div id=\"a\"></div>\(html)", "#x { flex: 1 }")
        #expect(across(page, "x") == ["50", "250"])
        page.setStyle("x", "margin", "0 10px")
        #expect(across(page, "x") == ["60", "230"])
        page.setStyle("x", "padding", "0 5px")
        #expect(across(page, "x") == ["60", "230"])
        page.setStyle("x", "max-width", "100px")
        #expect(across(page, "x") == ["60", "110"])
        page.setStyle("grid", "width", "100px")
        expectSettled(page)
        page.setStyle("grid", "display", "block")
        expectSettled(page)
    }

    @Test func anImageKeepsItsShape() {
        let page: GridPage = page("<div id=\"a\"></div><img id=\"x\" style=\"aspect-ratio: 5 / 1; flex: 1\">", "")
        #expect(page.rect("x") == "50 0 250 50")
        page.setStyle("x", "box-sizing", "border-box")
        page.setStyle("x", "zoom", "2")
        #expect(page.rect("x") == "50 0 250 50")
        expectSettled(page)
    }

    // CSS Flexbox 1 §4.5
    @Test(arguments: [("", "200"), ("min-width: 0", "150"), ("width: 300px", "200"), ("width: 300px; min-width: 0", "150"), ("width: 100px", "100"), ("max-width: 100%; min-width: 0", "150"), ("max-width: 20%", "60")])
    func anInputShrinksOnlyToItsOwnWidth(css: String, width: String) {
        let page: GridPage = page("<div id=\"a\"></div><input id=\"x\"><div id=\"b\"></div>", "#b { width: 100px; flex-shrink: 0 } #x { \(css) }")
        #expect(across(page, "x") == ["50", width])
        expectSettled(page)
    }

    @Test func aLabelStaysInTheMiddleOfAGrowingButton() throws {
        let page: GridPage = page("<button id=\"x\">Go</button>", "#x { flex: 1 }")
        let button: LayoutID = page.box("x")
        let line: LayoutID = try #require(page.tree.childrenIDs(of: button).first)
        let word: LayoutID = try #require(page.tree.childrenIDs(of: line).first)
        #expect(page.tree.width(button) == 300)
        #expect(abs(page.tree.x(word) - page.tree.x(button) - (300 - page.tree.font(word).measure("Go")) / 2) < 0.01)
    }
}
