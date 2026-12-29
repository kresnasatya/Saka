import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexColumnTests {
    private static let two: String = "<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>"

    private func page(_ content: String, _ css: String = "", box: String = "") -> GridPage {
        return GridPage(content, css: "html, body, div, p { margin: 0; padding: 0; } .s { width: 50px; height: 20px; } .t { height: 30px; } #in { width: 80px; height: 10px; } input, button, iframe { padding: 0; border: 0; } \(css)", box: "display: flex; flex-direction: column; \(box)")
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    // MARK: - Sharing the height

    // CSS Flexbox 1 §9.2 and §9.7
    @Test(arguments: [
        ("", "", "0 0 50 20", "0 20 50 20"), ("flex: 1", "", "0 0 50 80", "0 80 50 20"), ("flex: 1", "flex: 1", "0 0 50 50", "0 50 50 50"), ("flex: 1", "flex: 3", "0 0 50 25", "0 25 50 75"), ("flex-grow: 1", "", "0 0 50 80", "0 80 50 20"), ("flex-grow: 0.25", "", "0 0 50 35", "0 35 50 20"),
        ("flex: 0 0 30px", "flex: 0 0 25%", "0 0 50 30", "0 30 50 25"), ("flex-basis: 40px", "", "0 0 50 40", "0 40 50 20"), ("height: 150px", "height: 50px", "0 0 50 75", "0 75 50 25"), ("height: 150px; flex-shrink: 0", "", "0 0 50 150", "0 150 50 0"), ("height: 50%", "", "0 0 50 50", "0 50 50 20"),
        ("flex: 1; max-height: 30px", "", "0 0 50 30", "0 30 50 20"), ("flex: 1; max-height: 30px", "flex: 1", "0 0 50 30", "0 30 50 70"), ("flex: 1; min-height: 90px", "flex: 1", "0 0 50 90", "0 90 50 10"), ("height: 200px; min-height: 60px", "", "0 0 50 90.91", "0 90.91 50 9.09"), ("height: 200px; min-height: 95px", "", "0 0 50 95", "0 95 50 5"),
        ("margin: 5px 0 10px", "flex: 1", "0 5 50 20", "0 35 50 65"), ("padding: 5px 0; border: 1px solid red; flex: 1", "", "0 0 52 80", "0 80 50 20"), ("box-sizing: border-box; padding: 5px 0; flex: 0 0 40px", "", "0 0 50 40", "0 40 50 20"), ("zoom: 2", "flex: 1", "0 0 100 40", "0 40 50 60"),
    ])
    func theItemsShareTheHeight(first: String, second: String, a: String, b: String) {
        let page: GridPage = page(Self.two, "#a { \(first) } #b { \(second) }", box: "height: 100px")
        #expect(page.rects("a b") == [a, b])
        expectSettled(page)
    }

    @Test(arguments: ["height: 200px", "min-height: 200px"])
    func aFooterSitsAtTheBottom(box: String) {
        let page: GridPage = page("<div id=\"top\" class=\"t\"></div><div id=\"main\"><p id=\"text\" class=\"t\"></p></div><div id=\"foot\" class=\"t\"></div>", "#main { flex: 1 } #top, #foot { flex: none }", box: box)
        #expect(page.rects("grid main foot") == ["0 0 300 200", "0 30 300 140", "0 170 300 30"])
        page.setStyle("text", "height", "70px")
        #expect(page.rects("main foot") == ["0 30 300 140", "0 170 300 30"])
        expectSettled(page)
        page.setStyle("text", "height", "190px")
        #expect(page.rect("main") == "0 30 300 190")
        #expect(page.rect("foot") == "0 220 300 30")
        expectSettled(page)
        page.setStyle("text", "height", "10px")
        #expect(page.rects("grid main foot") == ["0 0 300 200", "0 30 300 140", "0 170 300 30"])
        expectSettled(page)
    }

    @Test(arguments: [("gap: 10px", "30", "50"), ("row-gap: 10px", "30", "50"), ("column-gap: 10px", "20", "40"), ("row-gap: 10%", "20", "40"), ("row-gap: 10%; height: 100px", "30", "100"), ("gap: 10px; max-height: 45px", "27.50", "45")])
    func aGapIsBetweenTheItems(box: String, top: String, height: String) {
        let page: GridPage = page(Self.two, box: box)
        #expect(page.rect("b").split(separator: " ")[1] == Substring(top))
        #expect(page.rect("grid") == "0 0 300 \(height)")
        expectSettled(page)
    }

    // MARK: - Without a height

    // CSS Flexbox 1 §9.2: a percentage of an unknown height counts as the content.
    @Test(arguments: [
        ("", "50"), ("flex: 1", "50"), ("flex: 1; overflow: hidden", "50"), ("flex: 1 1 0%; min-height: 0", "50"), ("flex: 1 1 50%; min-height: 0", "50"), ("flex: 1 1 0px; min-height: 0", "0"), ("flex: 1 1 0px", "50"), ("flex-basis: 70px", "70"), ("flex-basis: 70px; max-height: 60px", "60"), ("min-height: 80px", "80"), ("height: 15px", "15"), ("height: 15px; flex-basis: content", "50"),
    ])
    func aColumnIsAsTallAsItsItems(css: String, height: String) {
        let page: GridPage = page("<div id=\"a\"><p style=\"height: 50px\"></p></div><div id=\"b\" class=\"t\"></div>", "#a { \(css) }")
        #expect(page.rects("a b") == ["0 0 300 \(height)", "0 \(height) 300 30"])
        #expect(page.rect("grid") == "0 0 300 \((Int(height) ?? 0) + 30)")
        expectSettled(page)
    }

    @Test func anEmptyColumn() {
        #expect(page("").rect("grid") == "0 0 300 0")
        #expect(page(" \n ", box: "min-height: 40px; justify-content: space-around").rect("grid") == "0 0 300 40")
    }

    // MARK: - The smallest size

    // CSS Flexbox 1 §4.5
    @Test(arguments: [("", "50"), ("min-height: 0", "10"), ("overflow: hidden", "10"), ("overflow: clip", "50"), ("height: 40px", "40"), ("height: 90px", "50"), ("max-height: 35px", "35"), ("min-height: 60px", "60")])
    func anItemIsNotLowerThanItsContent(css: String, height: String) {
        let page: GridPage = page("<div id=\"a\"><p style=\"height: 50px\"></p></div><div id=\"b\" class=\"t\"></div>", "#a { \(css) } #b { flex: none }", box: "height: 40px")
        #expect(page.rect("a") == "0 0 300 \(height)")
        expectSettled(page)
    }

    // MARK: - Across the column

    // CSS Flexbox 1 §8.3 and §9.4
    @Test(arguments: [
        ("", "0 0 300 10"), ("align-items: stretch", "0 0 300 10"), ("align-items: center", "110 0 80 10"), ("align-items: flex-end", "220 0 80 10"), ("align-items: start", "0 0 80 10"), ("direction: rtl", "0 0 300 10"), ("direction: rtl; align-items: start", "220 0 80 10"), ("direction: rtl; align-items: end", "0 0 80 10"),
    ])
    func theItemsAreAlignedAcrossTheColumn(box: String, expected: String) {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div>", box: box)
        #expect(page.rect("a") == expected)
        expectSettled(page)
    }

    @Test(arguments: [
        ("align-self: center", "110 0 80 10"), ("align-self: stretch", "0 0 300 10"), ("align-self: stretch; max-width: 100px", "0 0 100 10"), ("align-self: stretch; width: 60px", "0 0 60 10"), ("align-self: end; width: 50%", "150 0 150 10"), ("align-self: stretch; margin: 0 10px 0 20px", "20 0 270 10"),
        ("align-self: stretch; margin-left: auto", "220 0 80 10"), ("align-self: stretch; margin: 0 auto", "110 0 80 10"), ("align-self: start; min-width: 90px", "0 0 90 10"), ("align-self: center; padding: 0 5px", "105 0 90 10"),
    ])
    func anItemHasItsOwnAlignment(css: String, expected: String) {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div>", "#a { \(css) }", box: "align-items: start")
        #expect(page.rect("a") == expected)
        expectSettled(page)
    }

    // MARK: - Along the column

    // CSS Flexbox 1 §8.2 and CSS Box Alignment 3 §4.3: "left" and "right" count as the start down a column.
    @Test(arguments: [
        ("normal", "0", "20"), ("center", "30", "50"), ("end", "60", "80"), ("flex-end", "60", "80"), ("left", "0", "20"), ("right", "0", "20"), ("space-between", "0", "80"), ("space-around", "15", "65"), ("space-evenly", "20", "60"), ("center; direction: rtl", "30", "50"), ("space-between; height: 30px", "0", "15"),
    ])
    func theColumnIsAligned(value: String, a: String, b: String) {
        let page: GridPage = page(Self.two, "#a, #b { margin: 0 }", box: "height: 100px; justify-content: \(value)")
        #expect(page.rects("a b").map({ String($0.split(separator: " ")[1]) }) == [a, b])
        expectSettled(page)
    }

    // CSS Flexbox 1 §8.1
    @Test(arguments: [("#b { margin-top: auto }", "0", "80"), ("#a { margin-bottom: auto }", "0", "80"), ("#a { margin: auto }", "30", "80"), ("#a, #b { margin: auto 0 }", "15", "65"), ("#b { margin-top: auto; flex: 1 }", "0", "20")])
    func anAutomaticMarginTakesTheSpace(css: String, a: String, b: String) {
        let page: GridPage = page(Self.two, css, box: "height: 100px; justify-content: center")
        #expect(page.rects("a b").map({ String($0.split(separator: " ")[1]) }) == [a, b])
        expectSettled(page)
    }

    // MARK: - What becomes an item

    // CSS Flexbox 1 §4
    @Test func textAndInlineElementsAreItems() {
        let page: GridPage = page("  <span id=\"a\" class=\"s\"></span> loose words <b id=\"b\" class=\"s\"></b>\n", "#b { float: right }", box: "gap: 5px")
        let children: [LayoutID] = page.tree.childrenIDs(of: page.box("grid"))
        #expect(children.count == 3)
        #expect(page.rect("a") == "0 0 50 20")
        let text: LayoutID = children[1]
        #expect(page.tree.y(text) == page.tree.y(page.box("a")) + 25)
        #expect(page.tree.x(page.box("b")) == page.tree.x(page.box("a")))
        #expect(abs(page.tree.y(page.box("b")) - page.tree.y(text) - page.tree.height(text) - 5) < 0.01)
        expectSettled(page)
    }

    // CSS Flexbox 1 §4.1: an absolute child stands where it would as the only item.
    @Test(arguments: [
        ("", "0 0 50 20"), ("justify-content: center", "0 40 50 20"), ("align-items: center", "125 0 50 20"), ("justify-content: end; align-items: end", "250 80 50 20"), ("justify-content: space-between", "0 0 50 20"), ("justify-content: right", "0 0 50 20"), ("direction: rtl", "250 0 50 20"), ("direction: rtl; align-items: end", "0 0 50 20"),
    ])
    func anAbsoluteChildFollowsTheAlignment(box: String, expected: String) {
        let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"x\" class=\"s\"></div>", "#x { position: absolute }", box: "height: 100px; position: relative; \(box)")
        #expect(page.rect("x") == expected)
        expectSettled(page)
        for direction: String in ["row", "column"] {
            page.setStyle("grid", "flex-direction", direction)
            expectSettled(page)
        }
        #expect(page.rect("x") == expected)
    }

    // MARK: - Replaced elements

    @Test(arguments: ["<input id=\"x\">", "<button id=\"x\">Go</button>", "<iframe id=\"x\"></iframe>", "<img id=\"x\" style=\"aspect-ratio: 10 / 1\">"])
    func aReplacedElementFillsTheColumn(html: String) {
        let page: GridPage = page("\(html)<div id=\"b\" class=\"t\"></div>", box: "height: 200px")
        #expect(page.rect("x").hasPrefix("0 0 300 "), "\(page.rect("x"))")
        #expect(!page.rect("x").hasSuffix(" 170"))
        page.setStyle("x", "flex", "1")
        #expect(page.rects("x b") == ["0 0 300 170", "0 170 300 30"])
        expectSettled(page)
        page.setStyle("x", "height", "20px")
        #expect(page.rects("x b") == ["0 0 300 170", "0 170 300 30"])
        page.setStyle("x", "margin", "10px 20px 30px")
        #expect(page.rect("x") == "20 10 260 130")
        expectSettled(page)
        page.setStyle("x", "max-width", "100px")
        page.setStyle("x", "max-height", "50px")
        #expect(page.rects("x b") == ["20 10 100 50", "0 90 300 30"])
        expectSettled(page)
        page.setStyle("x", "flex", "none")
        page.setStyle("grid", "display", "block")
        expectSettled(page)
    }

    @Test(arguments: [("<input id=\"x\">", "50 0 200"), ("<iframe id=\"x\" style=\"width: 100px\"></iframe>", "100 0 100"), ("<img id=\"x\" style=\"width: 100px; aspect-ratio: 5 / 1\">", "100 0 100")])
    func aCentredReplacedElementKeepsItsWidth(html: String, expected: String) {
        let page: GridPage = page(html, box: "align-items: center")
        #expect(page.rect("x").hasPrefix("\(expected) "), "\(page.rect("x"))")
        expectSettled(page)
    }

    // MARK: - Boxes in boxes

    // CSS Flexbox 1 §9.8: an item whose height the column gives has that height for its own items.
    @Test func boxesInBoxesPassTheHeightOn() {
        let page: GridPage = page(
            "<div id=\"r\"><div id=\"c\"><div id=\"top\" class=\"t\"></div><div id=\"main\"></div></div><div id=\"g\"><p id=\"p\"></p></div></div><div id=\"b\" class=\"t\"></div>",
            "#r { display: flex; flex: 1; } #c { display: flex; flex-direction: column; flex: 1 } #main { flex: 1 } #g { display: grid; flex: 1 }",
            box: "height: 200px"
        )
        #expect(page.rects("r c main p b") == ["0 0 300 170", "0 0 150 170", "0 30 150 140", "150 0 150 170", "0 170 300 30"])
        page.setStyle("grid", "height", "130px")
        #expect(page.rects("r c main p b") == ["0 0 300 100", "0 0 150 100", "0 30 150 70", "150 0 150 100", "0 100 300 30"])
        expectSettled(page)
        page.setStyle("grid", "height", "auto")
        #expect(page.rects("r main b") == ["0 0 300 30", "0 30 150 0", "0 30 300 30"])
        expectSettled(page)
    }

    // CSS Flexbox 1 §9.9.1: a column is as wide as its widest item.
    @Test(arguments: [("", "80"), ("padding: 0 4px", "88"), ("#a { flex: 1; flex-basis: 200px }", "80"), ("#a { margin: 0 20px }", "90"), ("gap: 30px", "80")])
    func aFloatedColumnFitsItsWidestItem(css: String, width: String) {
        let own: String = css.hasPrefix("#") ? "} \(css) #none {" : css
        let page: GridPage = page("<div id=\"f\"><div id=\"a\" class=\"s\"></div><div id=\"in\"></div></div>", "#f { float: left; display: flex; flex-direction: column; \(own) }", box: "display: block")
        #expect(page.rect("f").split(separator: " ")[2] == Substring(width))
        expectSettled(page)
    }

    @Test func manyNestedColumns() {
        let depth: Int = 300
        let content: String = String(repeating: "<div class=\"c\">", count: depth) + "<p id=\"in\"></p>" + String(repeating: "</div>", count: depth)
        let page: GridPage = page(content, ".c { display: flex; flex-direction: column; flex: 1 }", box: "height: 100px")
        #expect(page.rect("in") == "0 0 80 10")
        let counters: [String: Int] = profiler.snapshot().mapValues({ $0.count })
        #expect((counters["layout.visited"] ?? 0) < depth * depth)
        #expect(page.rect("grid") == "0 0 300 100")
    }

    // MARK: - Work

    @Test func aStillColumnIsNotLaidOutAgain() {
        let page: GridPage = page("<p id=\"a\">one</p><p id=\"b\">two</p><p id=\"c\">three</p><p id=\"d\">four</p>", "#b { flex: 1 }", box: "height: 300px")
        page.setStyle("a", "color", "red")
        page.setStyle("d", "padding-left", "3px")
        #expect((profiler.snapshot()["layout.visited"]?.count ?? 0) <= 5)
        expectSettled(page)
    }
}
