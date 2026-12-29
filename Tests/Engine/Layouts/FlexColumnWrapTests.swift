import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexColumnWrapTests {
    private static let three: String = "<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div><div id=\"c\" class=\"s\"></div>"

    private func page(_ content: String, _ css: String = "", box: String = "") -> GridPage {
        return GridPage(content, css: "html, body, div, p { margin: 0; padding: 0; } .s { width: 50px; height: 40px; } .k { width: 80px; height: 40px; } \(css)", box: "display: flex; flex-flow: column wrap; height: 100px; \(box)")
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    // CSS Flexbox 1 §9.3, §9.4 and §9.6
    @Test(arguments: [
        ("", "0 0 50 40", "0 40 50 40", "150 0 50 40"), ("align-content: start", "0 0 50 40", "0 40 50 40", "50 0 50 40"), ("align-content: center", "100 0 50 40", "100 40 50 40", "150 0 50 40"), ("align-content: space-between", "0 0 50 40", "0 40 50 40", "250 0 50 40"), ("gap: 10px", "0 0 50 40", "0 50 50 40", "155 0 50 40"), ("height: auto", "0 0 50 40", "0 40 50 40", "0 80 50 40"),
        ("height: auto; max-height: 100px", "0 0 50 40", "0 40 50 40", "150 0 50 40"), ("align-items: center", "50 0 50 40", "50 40 50 40", "200 0 50 40"), ("justify-content: end", "0 20 50 40", "0 60 50 40", "150 60 50 40"), ("direction: rtl", "250 0 50 40", "250 40 50 40", "100 0 50 40"), ("flex-wrap: wrap-reverse", "250 0 50 40", "250 40 50 40", "100 0 50 40"),
        ("flex-flow: column-reverse wrap", "0 60 50 40", "0 20 50 40", "150 60 50 40"), ("flex-wrap: wrap-reverse; align-content: start", "50 0 50 40", "50 40 50 40", "0 0 50 40"),
    ])
    func theItemsGoToTheNextColumn(box: String, a: String, b: String, c: String) {
        let page: GridPage = page(Self.three, box: box)
        #expect(page.rects("a b c") == [a, b, c])
        expectSettled(page)
    }

    @Test func itemsAreAsWideAsTheirColumn() {
        let page: GridPage = page("<div id=\"a\"><div class=\"k\"></div></div><div id=\"b\"><div class=\"s\"></div></div><div id=\"c\"><div class=\"s\"></div></div>", "#c { flex: 1 0 auto }", box: "align-content: start")
        #expect(page.rects("a b c") == ["0 0 80 40", "0 40 80 40", "80 0 50 100"])
        page.setStyle("grid", "align-content", "stretch")
        #expect(page.rects("a b c") == ["0 0 165 40", "0 40 165 40", "165 0 135 100"])
        page.setStyle("b", "max-width", "60px")
        #expect(page.rects("a b") == ["0 0 165 40", "0 40 60 40"])
        expectSettled(page)
    }

    // CSS Flexbox 1 §9.4: the lines are found with the widths that fit the contents.
    @Test func textKeepsTheHeightItWasMeasuredWith() {
        let page: GridPage = page("<p id=\"a\">some words that need more than a line</p><p id=\"b\">short</p><p id=\"c\">end</p>", "p { max-width: 120px }", box: "height: 70px")
        let first: String = page.rects("a b c").joined(separator: "|")
        page.setStyle("b", "color", "red")
        page.setStyle("grid", "margin-top", "3px")
        #expect(page.rects("a b c").joined(separator: "|") == first)
        expectSettled(page)
        for size: String in ["30px", "16px"] { page.setStyle("a", "font-size", size) }
        #expect(page.rects("a b c").joined(separator: "|") == first)
        expectSettled(page)
    }

    @Test(arguments: ["<input id=\"x\">", "<button id=\"x\">Go</button>", "<img id=\"x\" style=\"aspect-ratio: 10 / 1; width: 90px\">"])
    func replacedElements(html: String) {
        let page: GridPage = page("\(html)<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>", "input, button { padding: 0; border: 0 }")
        #expect(page.rect("x").hasPrefix("0 0 "))
        for value: String in ["70px", "10px", "auto"] {
            page.setStyle("x", "height", value)
            expectSettled(page)
        }
        page.setStyle("grid", "flex-flow", "row wrap")
        expectSettled(page)
    }

    @Test func nestedBoxesStayFast() {
        let depth: Int = 60
        let content: String = String(repeating: "<div class=\"n\">", count: depth) + "<p>some text here</p>" + String(repeating: "</div>", count: depth)
        let page: GridPage = page(content, ".n { display: flex; flex-flow: column wrap }")
        #expect((profiler.snapshot()["layout.visited"]?.count ?? 0) < depth * depth * 4)
        page.setStyle("grid", "width", "200px")
        #expect((profiler.snapshot()["layout.visited"]?.count ?? 0) < depth * depth * 4)
        expectSettled(page)
    }
}
