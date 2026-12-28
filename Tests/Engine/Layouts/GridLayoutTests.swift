import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridLayoutTests {
    private static let six: String = (1...6).map({ "<p id=\"i\($0)\"></p>" }).joined()

    // MARK: - Columns and rows

    // CSS Grid 1 §8.5
    @Test func sixItemsInThreeColumnsMakeTwoRows() {
        let page: GridPage = GridPage(Self.six, css: "p { height: 20px; } #i2 { height: 30px; }", box: "grid-template-columns: 50px 100px auto; gap: 6px 10px;")
        #expect(page.rects("i1 i2 i3 i4 i5 i6") == ["0 0 50 20", "60 0 100 30", "170 0 130 20", "0 36 50 20", "60 36 100 20", "170 36 130 20"])
        #expect(page.tree.height(page.box("grid")) == 56)
    }

    @Test func columnsMayBePercentagesAndFractions() {
        let page: GridPage = GridPage(Self.six, css: "p { height: 10px; }", box: "grid-template-columns: 10% 1fr 2fr; gap: 0 5%;")
        #expect(page.rects("i1 i2 i3") == ["0 0 30 10", "45 0 80 10", "140 0 160 10"])
    }

    @Test func aGridWithoutColumnsStacks() {
        let page: GridPage = GridPage(Self.six, css: "p { height: 10px; }", box: "gap: 4px;")
        #expect(page.rects("i1 i2") == ["0 0 300 10", "0 14 300 10"])
        #expect(page.tree.height(page.box("grid")) == 80)
    }

    @Test func anEmptyGridHasNoHeight() {
        let page: GridPage = GridPage("", css: "", box: "grid-template-columns: 1fr 1fr; gap: 10px;")
        #expect(page.tree.height(page.box("grid")) == 0)
    }

    // MARK: - Items

    @Test func paddingBordersAndMarginsStayInTheCell() {
        let page: GridPage = GridPage(
            "<p id=\"a\"></p><p id=\"b\"></p><p id=\"c\"></p>",
            css: "#a { margin: 1px 2px 3px 4px; padding: 5px; border: 1px solid black; height: 10px; } #b { margin: 10px; } #c { height: 5px; }",
            box: "grid-template-columns: 100px 100px; padding: 7px; border: 2px solid black;"
        )
        #expect(page.rects("a b c") == ["4 1 94 22", "110 10 80 6", "0 26 100 5"])
    }

    // CSS Grid 1 §6.2
    @Test func anItemWithoutASizeFillsItsCell() {
        let page: GridPage = GridPage("<p id=\"a\"></p><p id=\"b\"></p><p id=\"c\"></p>", css: "#a { height: 40px; } #b { padding: 3px; } #c { width: 20px; }", box: "grid-template-columns: 100px 100px 100px;")
        #expect(page.rects("a b c") == ["0 0 100 40", "100 0 100 40", "200 0 20 40"])
    }

    @Test func rowsFillAGridWithAHeight() {
        let page: GridPage = GridPage(Self.six, css: "#i1 { height: 20px; }", box: "grid-template-columns: 1fr 1fr 1fr; height: 100px; row-gap: 20px;")
        #expect(page.rects("i1 i2 i4") == ["0 0 100 20", "100 0 100 50", "0 70 100 30"])
        #expect(page.tree.height(page.box("grid")) == 100)
    }

    // CSS Grid 1 §6
    @Test func textIsAnItemAndWhiteSpaceIsNot() throws {
        let page: GridPage = GridPage("", css: "", box: "grid-template-columns: 100px 100px;")
        page.enableScripts()
        page.run("var g = $('grid'); g.append(' \\n ', 'text', document.createElement('p'), '  ', document.createElement('p')); g.children[0].id = 'a'; g.children[1].id = 'b'; $('b').style.height = '5px'")
        let grid: LayoutID = page.box("grid")
        #expect(page.tree.childrenIDs(of: grid).count == 3)
        #expect(page.rect("a").hasPrefix("100 0 100 "))
        #expect(page.tree.width(page.tree.childrenIDs(of: grid)[0]) == 100)
        #expect(page.tree.y(page.box("b")) > page.tree.y(page.box("a")))
        #expect(page.tree.x(page.box("b")) == page.tree.x(grid))
        expectIncrementalMatchesFull(page.page)
    }

    @Test func onlyTextStaysInTheFirstColumn() {
        let page: GridPage = GridPage("some text", css: "", box: "grid-template-columns: 60px 1fr;")
        let grid: LayoutID = page.box("grid")
        #expect(page.tree.childrenIDs(of: grid).map({ page.tree.width($0) }) == [60])
    }

    // CSS Grid 1 §9
    @Test(arguments: ["absolute", "fixed"])
    func aBoxOutOfTheFlowTakesNoCell(position: String) {
        let page: GridPage = GridPage("<p id=\"a\"></p><p id=\"out\"></p><p id=\"b\"></p>", css: "p { height: 10px; } #out { position: \(position); height: 50px; }", box: "grid-template-columns: 100px 100px;")
        #expect(page.rects("a b") == ["0 0 100 10", "100 0 100 10"])
        #expect(page.rect("out").hasPrefix("0 0 "))
        #expect(page.tree.height(page.box("grid")) == 10)
    }

    // CSS Grid 1 §5.1
    @Test func floatsDoNotFloatInAGrid() {
        let page: GridPage = GridPage("<p id=\"a\"></p><p id=\"b\"></p>", css: "p { height: 10px; } #a { float: right; } #b { clear: both; }", box: "grid-template-columns: 100px 100px;")
        #expect(page.rects("a b") == ["0 0 100 10", "100 0 100 10"])
    }

    @Test func aFloatInAnItemStaysThere() {
        let page: GridPage = GridPage("<div id=\"a\"><p id=\"f\"></p></div><div id=\"b\"><p id=\"c\">x</p></div>", css: "#f { float: left; width: 90px; height: 50px; } #c { clear: both; }", box: "grid-template-columns: 100px 100px;")
        #expect(page.rect("c").hasPrefix("100 0 100 "))
    }

    @Test func listItemsKeepTheirIndent() {
        let page: GridPage = GridPage("<li id=\"a\">x</li><li id=\"b\">x</li>", css: "", box: "grid-template-columns: 100px 100px;")
        #expect(page.rect("b").hasPrefix("\(Int(100 + liIndent)) 0 \(Int(100 - liIndent)) "))
    }

    // MARK: - Content

    @Test func automaticColumnsFollowTheirText() throws {
        let page: GridPage = GridPage("<p id=\"a\">short</p><p id=\"b\">a much longer text</p>", css: "", box: "grid-template-columns: max-content auto;")
        let font: BrowserFont = page.tree.fontFor(page.element("a").ref.id, zoom: 1)
        let width: CGFloat = font.measure("short") + font.spaceWidth
        #expect(abs(page.tree.width(page.box("a")) - width) < 0.01)
        #expect(abs(page.tree.width(page.box("a")) + page.tree.width(page.box("b")) - 300) < 0.01)
        #expect(page.page.lineIDs(in: page.element("a")).count == 1)
    }

    // CSS Grid 1 §5.2
    @Test func aFloatedGridIsAsWideAsItsColumns() {
        let page: GridPage = GridPage("<div id=\"f\"><p id=\"a\"></p><p id=\"b\"></p></div>", css: "#grid { display: block; } #f { display: grid; float: left; grid-template-columns: 30px auto; gap: 6px; } #b { width: 40px; height: 5px; }")
        #expect(page.rect("f") == "0 0 76 5")
        #expect(page.rect("b") == "36 0 40 5")
    }

    @Test func aGridInAGrid() {
        let page: GridPage = GridPage(
            "<p id=\"a\"></p><div id=\"inner\"><p id=\"b\"></p><p id=\"c\"></p></div>",
            css: "#a { height: 50px; } #inner { display: grid; grid-template-columns: 40px 40px; gap: 5px; } #b { height: 10px; }",
            box: "grid-template-columns: 1fr auto;"
        )
        #expect(page.rects("a inner b c") == ["0 0 215 50", "215 0 85 50", "215 0 40 10", "260 0 40 50"])
    }

    @Test func rowsContinueAfterAGridInAGrid() {
        let page: GridPage = GridPage(
            "<div id=\"first\"><p id=\"a\"></p><p id=\"b\"></p></div><p id=\"middle\"></p><div id=\"last\"><p id=\"c\"></p></div>",
            css: "#first, #last { display: grid; } #a { height: 10px; } #b { height: 20px; } #middle { height: 5px; } #c { height: 7px; }",
            box: "row-gap: 4px;"
        )
        #expect(page.rects("first a b middle last c") == ["0 0 300 30", "0 0 300 10", "0 10 300 20", "0 34 300 5", "0 43 300 7", "0 43 300 7"])
        #expect(page.tree.height(page.box("grid")) == 50)
    }

    @Test func gridsAndBlocksTakeTurns() {
        let page: GridPage = GridPage(
            "<div id=\"wrap\"><div id=\"inner\"><div id=\"out\"><p id=\"o\"></p></div><p id=\"a\"></p><div id=\"deep\"><p id=\"b\"></p><p id=\"c\"></p></div></div><p id=\"d\"></p></div><p id=\"after\"></p>",
            css: "#inner, #deep, #out { display: grid; } #out { position: absolute; } #o { height: 50px; } #a { height: 10px; } #b { height: 20px; } #c { height: 5px; } #d { height: 8px; } #after { height: 6px; }"
        )
        #expect(page.rects("wrap inner a deep b c d after") == ["0 0 300 43", "0 0 300 35", "0 0 300 10", "0 10 300 25", "0 10 300 20", "0 30 300 5", "0 35 300 8", "0 43 300 6"])
        #expect(page.rect("o").hasPrefix("0 0 "))
        #expect(page.tree.height(page.box("out")) == 50)
        #expect(page.tree.height(page.box("grid")) == 49)
    }

    // CSS Sizing 3 §5.2.1
    @Test func aPercentageImageDoesNotPushItsColumn() throws {
        let page: GridPage = GridPage("<img id=\"a\"><img id=\"b\">", css: "img { max-width: 100%; }", box: "grid-template-columns: 1fr 1fr;")
        page.element("a").pageImage = PageImage(image: makeTestImage(width: 800, height: 400), isReadable: true)
        page.page.frame.setNeedsLayout()
        LayoutInvalidation.imageChanged(page.element("a").ref)
        page.page.frame.render()
        let image: LayoutID = try #require(page.page.embedID(in: page.element("a"), .image))
        #expect(page.tree.width(image) == 150)
        expectIncrementalMatchesFull(page.page)
    }

    // MARK: - Page

    @Test func zoomGrowsColumnsAndGaps() {
        let page: GridPage = GridPage("<p id=\"a\"></p><p id=\"b\"></p>", css: "p { height: 10px; }", box: "grid-template-columns: 30px auto; gap: 6px; zoom: 2;")
        #expect(page.rects("a b") == ["0 0 60 20", "72 0 528 20"])
    }

    // CSS Grid 1 §8.3: columns start at the inline start edge.
    @Test func rightToLeftStartsAtTheRight() {
        let page: GridPage = GridPage("<p id=\"a\"></p><p id=\"b\"></p>", css: "p { height: 10px; } #b { width: 20px; }", box: "grid-template-columns: 30px 100px; gap: 6px; direction: rtl;")
        #expect(page.rects("a b") == ["270 0 30 10", "244 0 20 10"])
    }

    // MARK: - Chosen places

    @Test func thePicturesShareACellBesideTheText() {
        let page: GridPage = GridPage(
            "<p id=\"one\"></p><p id=\"two\"></p><p id=\"text\">Success!</p>",
            css: "#one, #two { grid-area: 1 / 1; height: 30px; } #text { grid-column: 2; }",
            box: "grid-template-columns: 30px auto; gap: 6px;"
        )
        #expect(page.rects("one two text") == ["0 0 30 30", "0 0 30 30", "36 0 264 30"])
    }

    @Test func aSpanCoversTheGaps() {
        let page: GridPage = GridPage(Self.six, css: "p { height: 10px; } #i1 { grid-column: span 2; } #i2 { grid-row: span 2; height: 50px; }", box: "grid-template-columns: 50px 50px 50px; gap: 10px;")
        #expect(page.rects("i1 i2 i3 i4 i5") == ["0 0 110 10", "120 0 50 50", "0 30 50 10", "60 30 50 10", "0 60 50 10"])
    }

    // CSS Grid 1 §7.5
    @Test func aColumnThatWasNotNamedIsAutomatic() {
        let page: GridPage = GridPage("<p id=\"a\"></p><p id=\"b\"></p>", css: "p { height: 10px; } #b { grid-column: 2; }", box: "grid-template-columns: 100px;")
        #expect(page.rects("a b") == ["0 0 100 10", "100 0 200 10"])
    }

    @Test func absurdPlacesDoNotHang() {
        let page: GridPage = GridPage(Self.six, css: "p { height: 10px; } #i1 { grid-area: 99999999 / 99999999; } #i2 { grid-column: span 99999999; }", box: "grid-template-columns: 1fr;")
        #expect(page.tree.height(page.box("grid")) >= 10)
    }
}
