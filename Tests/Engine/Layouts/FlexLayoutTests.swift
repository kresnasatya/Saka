import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexLayoutTests {
    private static let rules: String = "html, body, div, p { margin: 0; padding: 0; } .s { width: 50px; height: 20px; } .t { height: 30px; } #in { width: 80px; height: 10px; }"

    private func page(_ content: String, _ css: String = "", box: String = "") -> GridPage {
        return GridPage(content, css: "\(Self.rules) \(css)", box: "display: flex; \(box)")
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    // MARK: - One row

    // CSS Flexbox 1 §9.2 and §9.7
    @Test(arguments: [
        ("", "", "0 0 50 20", "50 0 50 20"), ("", "flex: 1", "0 0 50 20", "50 0 250 20"), ("flex: 1", "flex: 1", "0 0 150 20", "150 0 150 20"), ("flex: 1", "flex: 2", "0 0 100 20", "100 0 200 20"), ("flex-grow: 1", "flex-grow: 3", "0 0 100 20", "100 0 200 20"), ("flex-grow: 0.25", "", "0 0 100 20", "100 0 50 20"),
        ("flex: 0 0 120px", "flex: 0 0 25%", "0 0 120 20", "120 0 75 20"), ("flex-basis: 100px", "width: 25%", "0 0 100 20", "100 0 75 20"), ("width: 200px", "width: 400px", "0 0 100 20", "100 0 200 20"), ("width: 200px; flex-shrink: 0", "width: 400px", "0 0 200 20", "200 0 100 20"), ("width: 200px; flex-shrink: 3", "width: 200px", "0 0 125 20", "125 0 175 20"),
        ("flex: 1; max-width: 60px", "flex: 1", "0 0 60 20", "60 0 240 20"), ("flex: 1; min-width: 200px", "flex: 1", "0 0 200 20", "200 0 100 20"), ("width: 400px; min-width: 280px", "width: 400px", "0 0 280 20", "280 0 20 20"), ("width: 400px; flex: none", "", "0 0 400 20", "400 0 0 20"),
        ("margin: 0 10px 5px 20px", "flex: 1", "20 0 50 20", "80 0 220 20"), ("padding: 0 5px; border: 1px solid red; flex: 1", "flex: 1", "0 0 156 22", "156 0 144 20"), ("box-sizing: border-box; padding: 0 5px", "", "0 0 50 20", "50 0 50 20"), ("zoom: 2", "flex: 1", "0 0 100 40", "100 0 200 20"), ("flex-basis: content", "", "0 0 0 20", "0 0 50 20"),
    ])
    func theItemsShareTheRow(first: String, second: String, a: String, b: String) {
        let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>", "#a { \(first) } #b { \(second) }")
        #expect(page.rects("a b") == [a, b])
        expectSettled(page)
    }

    @Test(arguments: [("gap: 10px", "60"), ("column-gap: 10%", "80"), ("gap: 40px 5px", "55"), ("gap: normal", "50"), ("padding: 7px", "50"), ("", "50")])
    func aGapIsBetweenTheItems(box: String, left: String) {
        let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>", "#b { flex: 1 }", box: box)
        #expect(page.rects("a b") == ["0 0 50 20", "\(left) 0 \(300 - (Int(left) ?? 0)) 20"])
        expectSettled(page)
    }

    @Test func theBoxIsAsTallAsItsTallestItem() {
        let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"b\"><p class=\"t\"></p><p class=\"t\"></p></div>", "#a { margin-bottom: 50px }")
        #expect(page.rect("grid") == "0 0 300 70")
        page.setStyle("a", "margin-bottom", "0")
        #expect(page.rect("grid") == "0 0 300 60")
        page.setStyle("b", "display", "none")
        #expect(page.rect("grid") == "0 0 300 20")
        expectSettled(page)
        #expect(self.page("").rect("grid") == "0 0 300 0")
        #expect(self.page("<div id=\"a\" class=\"s\"></div>", box: "min-height: 90px").rect("grid") == "0 0 300 90")
    }

    // CSS Flexbox 1 §5.1: the row starts on the right in right-to-left text.
    @Test func rightToLeftTextTurnsTheRowAround() {
        let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>", box: "direction: rtl; gap: 10px")
        #expect(page.rects("a b") == ["250 0 50 20", "190 0 50 20"])
        expectSettled(page)
    }

    // MARK: - The smallest size

    // CSS Flexbox 1 §4.5
    @Test(arguments: [
        ("flex: 1", "80"), ("flex: 1; min-width: 0", "50"), ("flex: 1; overflow: hidden", "50"), ("flex: 1; overflow: clip", "80"), ("flex: 1; max-width: 60px", "60"), ("flex: 1; min-width: 90px", "90"), ("width: 70px", "70"), ("width: 200px", "80"), ("width: 200px; min-width: auto", "80"), ("width: 200px; min-width: 0", "50"), ("flex: 0 1 10px", "80"),
    ])
    func anItemIsNotNarrowerThanItsContent(css: String, width: String) {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div><div id=\"b\" class=\"s\"></div>", "#b { flex: 0 0 250px } #a { \(css) }")
        #expect(page.rect("a") == "0 0 \(width) 20")
        expectSettled(page)
    }

    @Test func aLongWordKeepsTheItemWide() {
        let page: GridPage = page("<p id=\"a\">Donaudampfschifffahrtsgesellschaft</p><p id=\"b\">some more words that can break</p>", box: "width: 200px")
        let word: CGFloat = page.tree.width(page.box("a"))
        #expect(word > 150)
        #expect(page.tree.width(page.box("b")) < 80)
        page.setStyle("a", "min-width", "0")
        #expect(page.tree.width(page.box("a")) < word)
        expectSettled(page)
    }

    // MARK: - What becomes an item

    // CSS Flexbox 1 §4: text beside elements becomes an item, white space does not, and floats do nothing.
    @Test func textAndInlineElementsAreItems() {
        let page: GridPage = page("  <span id=\"a\" class=\"s\"></span> loose words <!-- c --> <b id=\"b\" class=\"s\"></b>\n", "#b { float: right }")
        let children: [LayoutID] = page.tree.childrenIDs(of: page.box("grid"))
        #expect(children.count == 3)
        #expect(page.rect("a") == "0 0 50 20")
        let text: LayoutID = children[1]
        #expect(page.tree.x(text) == page.tree.x(page.box("a")) + 50)
        #expect(page.tree.x(page.box("b")) == page.tree.x(text) + page.tree.width(text))
        expectSettled(page)
    }

    // CSS Flexbox 1 §4.1: a box out of the flow is not an item.
    @Test func anAbsoluteChildTakesNoPlace() {
        let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"x\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>", "#x { position: absolute }", box: "gap: 5px; position: relative")
        #expect(page.rects("a b x") == ["0 0 50 20", "55 0 50 20", "0 0 50 20"])
        page.setStyle("x", "right", "0")
        #expect(page.rect("x") == "250 0 50 20")
        page.setStyle("x", "position", "static")
        #expect(page.rects("a x b") == ["0 0 50 20", "55 0 50 20", "110 0 50 20"])
        expectSettled(page)
    }

    @Test func wrappingAndReverseAreNotSwitchedOn() {
        for box: String in ["flex-direction: column-reverse", "flex-wrap: wrap", "flex-direction: row-reverse"] {
            let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>", box: box)
            #expect(page.rects("a b") == ["0 0 50 20", "0 20 50 20"])
            page.setStyle("grid", "flex-flow", "row nowrap")
            #expect(page.rects("a b") == ["0 0 50 20", "50 0 50 20"])
            expectSettled(page)
        }
    }

    // MARK: - Boxes in boxes

    @Test func aRowInARowAndInAGrid() {
        let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"r\"><div id=\"b\" class=\"s\"></div><div id=\"g\"><p id=\"c\" class=\"t\"></p><p id=\"d\" class=\"t\"></p></div></div>", "#r { display: flex; flex: 1; gap: 10px } #g { display: grid; grid-template-columns: 1fr 1fr; flex: 1 }")
        #expect(page.rects("r b g c d") == ["50 0 250 30", "50 0 50 20", "110 0 190 30", "110 0 95 30", "205 0 95 30"])
        page.setStyle("grid", "width", "200px")
        #expect(page.rects("r d") == ["50 0 150 30", "155 0 45 30"])
        expectSettled(page)
    }

    // CSS Flexbox 1 §9.9.1: a whole flex box is as wide as its items beside each other.
    @Test(arguments: [
        ("", "110"), ("gap: 0", "100"), ("padding: 0 4px", "118"), ("#a { flex: 1 }", "110"), ("#a { flex: 0 0 90px }", "150"), ("#a { margin: 0 7px }", "124"), ("#a { min-width: 60px }", "120"), ("#b { display: none }", "50"), ("#a { flex-basis: 20px; flex-grow: 0 }", "80"),
    ])
    func aFloatedFlexBoxFitsItsItems(css: String, width: String) {
        let own: String = css.hasPrefix("#") ? "} \(css) #none {" : css
        let page: GridPage = GridPage("<div id=\"f\"><div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div></div>", css: "\(Self.rules) #f { float: left; display: flex; gap: 10px; \(own) }", box: "display: block")
        #expect(page.rect("f").split(separator: " ")[2] == Substring(width))
        expectSettled(page)
    }
}
