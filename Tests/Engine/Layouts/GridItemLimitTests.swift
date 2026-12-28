import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridItemLimitTests {
    private func page(_ css: String, box: String = "grid-template-columns: 100px 200px") -> GridPage {
        return GridPage("<div id=\"a\"></div><div id=\"b\"><div id=\"in\"></div></div>", css: "html, body, div { margin: 0; padding: 0; } #a { height: 60px; } #in { height: 20px; } #b { \(css) }", box: box)
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    // CSS Grid 1 §6.2 and §10.2: an item stays within its limits, and its auto margins take the rest of its area.
    @Test(arguments: [
        ("", "100 0 200 60"), ("max-width: 50px", "100 0 50 60"), ("min-width: 250px", "100 0 250 60"), ("width: 50%", "100 0 100 60"), ("max-width: 25%", "100 0 50 60"), ("max-width: 50px; margin: 0 auto; } #in { width: 80px", "175 0 50 60"), ("width: 50px; margin-left: auto", "250 0 50 60"), ("width: 50px; margin: 0 auto 0 5px", "105 0 50 60"),
        ("width: 250px; margin: 0 auto", "100 0 250 60"), ("max-width: 50px; padding: 5px", "100 0 60 60"), ("max-width: 50px; justify-self: end; } #in { width: 80px", "250 0 50 60"), ("width: 50%; justify-self: center", "150 0 100 60"),
        ("max-height: 30px", "100 0 200 30"), ("min-height: 90px", "100 0 200 90"), ("max-height: 30px; align-self: end", "100 40 200 20"), ("margin: auto 0", "100 20 200 20"), ("margin: 0 auto", "200 0 0 60"), ("margin-top: auto; max-width: 50px", "100 40 50 20"), ("width: 50px; margin: auto", "175 20 50 20"),
    ])
    func anItemIsPlacedInItsArea(css: String, expected: String) {
        let page: GridPage = page(css)
        #expect(page.rect("b") == expected)
        expectSettled(page)
    }

    // CSS Grid 1 §6.6: a smallest width that is written replaces the automatic one.
    @Test(arguments: [("", 500), ("min-width: 0", 100), ("min-width: 150px", 150), ("max-width: 120px", 120)] as [(String, CGFloat)])
    func theSmallestWidthDecidesTheColumn(css: String, width: CGFloat) {
        let wide: GridPage = GridPage("<div id=\"a\"></div><div id=\"b\"><div id=\"in\"></div></div>", css: "html, body, div { margin: 0; padding: 0; } #in { height: 20px; width: 500px; } #b { \(css) }", box: "grid-template-columns: 200px 1fr")
        #expect(wide.rect("b") == "200 0 \(Int(width)) 20")
        expectSettled(wide)
    }

    // CSS Grid 1 §6.2: a percentage of an image is of its area, whatever its margins and alignment.
    @Test(arguments: [("max-width: 50%", "100 100"), ("max-width: 50%; margin: 0 auto", "150 100"), ("max-width: 50%; justify-self: end", "200 100"), ("width: 25%; margin-left: auto", "250 50"), ("max-width: 40px; margin: 0 auto", "180 40")])
    func anImageTakesItsPercentageFromItsArea(css: String, expected: String) {
        let page: GridPage = GridPage("<div></div><img id=\"b\" width=\"400\" height=\"10\">", css: "html, body, div { margin: 0; padding: 0; } #b { \(css) }", box: "grid-template-columns: 100px 200px")
        #expect(page.rect("b").split(separator: " ").enumerated().filter({ $0.offset != 1 }).prefix(2).map({ String($0.element) }).joined(separator: " ") == expected)
        expectSettled(page)
        for value: String in ["block", "grid"] {
            page.setStyle("grid", "display", value)
            expectSettled(page)
        }
    }

    @Test(arguments: [("margin-left: auto", "150 0 50 60"), ("margin-right: auto", "0 0 50 60"), ("margin: 0 auto", "75 0 50 60")])
    func anAutoMarginKeepsItsSideInRightToLeftText(css: String, expected: String) {
        let page: GridPage = page("width: 50px; \(css)", box: "grid-template-columns: 100px 200px; direction: rtl")
        #expect(page.rect("b") == expected)
        expectSettled(page)
    }

    // CSS Grid 1 §11.8: the rows of a grid without a height share its smallest height.
    @Test func theRowsFillTheSmallestHeight() {
        let page: GridPage = page("", box: "grid-template-columns: 300px; min-height: 200px")
        #expect(page.rects("a b") == ["0 0 300 60", "0 120 300 80"])
        page.setStyle("grid", "min-height", "0")
        #expect(page.rects("a b") == ["0 0 300 60", "0 60 300 20"])
        expectSettled(page)
    }

    @Test(arguments: [("b", "max-width", ["40px", "none"]), ("b", "min-width", ["0", "400px", "auto"]), ("b", "min-height", ["200px", "auto"]), ("b", "max-height", ["5px", "none"]), ("b", "margin", ["auto", "0 auto", "0"]), ("a", "min-width", ["180px", "auto"]), ("grid", "min-height", ["300px", "auto"]), ("grid", "max-width", ["150px", "none"])])
    func aChangeCanBeTakenBack(id: String, property: String, values: [String]) {
        let page: GridPage = page("", box: "grid-template-columns: auto 1fr")
        for value: String in values {
            page.setStyle(id, property, value)
            expectSettled(page)
        }
    }
}
