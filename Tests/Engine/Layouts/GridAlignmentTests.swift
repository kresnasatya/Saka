import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridAlignmentTests {
    private func rect(_ css: String, item: String = "", box: String = "") -> String {
        let page: GridPage = GridPage(
            "<p id=\"tall\"></p><p id=\"x\"></p>",
            css: "#tall { height: 100px; } #x { width: 20px; height: 10px; \(item) }",
            box: "grid-template-columns: 100px 100px; \(box) \(css)"
        )
        return page.rect("x")
    }

    // CSS Grid 1 §10.4
    @Test(arguments: [
        ("normal", "100 0 20 10"), ("stretch", "100 0 20 10"), ("start", "100 0 20 10"), ("flex-start", "100 0 20 10"), ("center", "100 45 20 10"), ("end", "100 90 20 10"), ("flex-end", "100 90 20 10"), ("self-end", "100 90 20 10"),
    ])
    func aSmallItemInATallRow(keyword: String, expected: String) {
        #expect(rect("align-items: \(keyword);") == expected)
        #expect(rect("", item: "align-self: \(keyword);") == expected)
    }

    // CSS Grid 1 §10.3
    @Test(arguments: [("normal", "100 0 20 10"), ("start", "100 0 20 10"), ("center", "140 0 20 10"), ("end", "180 0 20 10"), ("left", "100 0 20 10"), ("right", "180 0 20 10")])
    func aSmallItemInAWideColumn(keyword: String, expected: String) {
        #expect(rect("justify-items: \(keyword);") == expected)
        #expect(rect("", item: "justify-self: \(keyword);") == expected)
    }

    @Test func theItemDecidesOverItsGrid() {
        #expect(rect("place-items: center;") == "140 45 20 10")
        #expect(rect("place-items: end center;") == "140 90 20 10")
        #expect(rect("place-items: center;", item: "place-self: end start;") == "100 90 20 10")
        #expect(rect("place-items: center;", item: "align-self: auto;") == "140 45 20 10")
    }

    @Test func marginsAreAlignedWithTheItem() {
        #expect(rect("place-items: center;", item: "margin: 10px 0 0 30px;") == "155 50 20 10")
        #expect(rect("place-items: end;", item: "margin: 10px;") == "170 80 20 10")
    }

    @Test func aTooLargeItemStaysCentered() {
        #expect(rect("place-items: center;", item: "width: 140px; height: 120px;", box: "height: 100px;") == "80 0 140 120")
    }

    // CSS Grid 1 §8.3: columns start at the inline start edge.
    @Test(arguments: [("start", "80 0 20 10"), ("center", "40 0 20 10"), ("end", "0 0 20 10"), ("left", "0 0 20 10"), ("right", "80 0 20 10")])
    func rightToLeft(keyword: String, expected: String) {
        #expect(rect("justify-items: \(keyword); direction: rtl; width: 200px;") == expected)
    }

    // CSS Grid 1 §6.2
    @Test func anAlignedItemIsAsLargeAsItsContent() throws {
        let page: GridPage = GridPage("<p id=\"a\">short</p><p id=\"b\">a b c d e f g h i j k l m n o p q r s t u v w x y z</p>", css: "p { padding: 5px; }", box: "grid-template-columns: 150px 150px; place-items: center;")
        let font: BrowserFont = page.tree.fontFor(page.element("a").ref.id, zoom: 1)
        #expect(abs(page.tree.width(page.box("a")) - font.measure("short") - font.spaceWidth) < 0.01)
        #expect(page.page.lineIDs(in: page.element("a")).count == 1)
        #expect(page.tree.width(page.box("b")) == 140)
        #expect(page.tree.height(page.box("a")) < page.tree.height(page.box("b")))
        let a: Rect = page.tree.selfRect(page.box("a"))
        let b: Rect = page.tree.selfRect(page.box("b"))
        #expect(abs((a.top + a.bottom) - (b.top + b.bottom)) < 0.01)
    }

    @Test func aStretchedGridCentersInsideItsCell() {
        let page: GridPage = GridPage("<p id=\"tall\"></p><div id=\"inner\"><p id=\"x\"></p></div>", css: "#tall { height: 100px; } #inner { display: grid; place-items: center; } #x { width: 20px; height: 10px; }", box: "grid-template-columns: 100px 100px;")
        #expect(page.rects("inner x") == ["100 0 100 100", "140 45 20 10"])
        page.setStyle("tall", "height", "50px")
        #expect(page.rects("inner x") == ["100 0 100 50", "140 20 20 10"])
        expectIncrementalMatchesFull(page.page)
    }

    @Test func aChangeMovesAlignedItems() {
        let page: GridPage = GridPage("<p id=\"a\">one</p><p id=\"b\">two two</p><p id=\"c\">three</p><p id=\"d\">four</p>", css: "", box: "grid-template-columns: 1fr 1fr; place-items: center;")
        for (id, property, value) in [
            ("a", "height", "90px"), ("b", "width", "60px"), ("b", "font-size", "30px"), ("grid", "align-items", "end"), ("grid", "justify-items", "stretch"), ("a", "align-self", "start"), ("d", "justify-self", "end"), ("a", "height", "auto"),
            ("grid", "direction", "rtl"), ("grid", "height", "300px"), ("grid", "place-items", "normal"), ("d", "place-self", "center"), ("grid", "width", "100px"),
        ] {
            page.setStyle(id, property, value)
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page.page)
        }
    }

    @Test(arguments: [
        ("align-items: CENTER", "align-items", "center"), ("place-items: center", "justify-items", "center"), ("place-items: start end", "place-items", "start end"), ("place-self: center", "place-self", "center"), ("", "align-items", "normal"), ("", "justify-self", "auto"),
        ("align-items: end; align-items: nonsense", "align-items", "end"), ("align-items: end; align-items: auto", "align-items", "end"), ("align-items: end; align-items: left", "align-items", "end"), ("place-items: end; place-items: center left right", "align-items", "end"),
        ("align-self: end; align-self: auto", "align-self", "auto"), ("align-items: end; align-items: center center", "align-items", "end"), ("align-items: end; align-items: flex-start", "align-items", "flex-start"), ("place-items: end; place-items: unset", "place-items", "normal"),
    ])
    func keywordsAreReadAndGivenBack(css: String, name: String, expected: String) {
        let page: GridPage = GridPage("", css: "#grid { \(css) }")
        page.enableScripts()
        #expect(page.page.frame.js.evaluate("getComputedStyle(document.getElementById('grid')).getPropertyValue('\(name)')") == expected)
    }
}
