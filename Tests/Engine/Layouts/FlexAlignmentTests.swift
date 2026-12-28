import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexAlignmentTests {
    private func page(_ content: String, _ css: String = "", box: String = "") -> GridPage {
        return GridPage(content, css: "html, body, div, p { margin: 0; padding: 0; } .s { width: 50px; height: 20px; } .t { width: 50px; height: 40px; } #in { width: 50px; height: 10px; } \(css)", box: "display: flex; \(box)")
    }

    private func two(_ box: String, _ css: String = "") -> GridPage {
        return page("<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"t\"></div>", css, box: box)
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    private func lefts(_ page: GridPage) -> [String] {
        return page.rects("a b").map({ String($0.split(separator: " ")[0]) })
    }

    // MARK: - Along the row

    // CSS Flexbox 1 §8.2 and CSS Box Alignment 3 §4.3
    @Test(arguments: [
        ("normal", "0", "50"), ("start", "0", "50"), ("flex-start", "0", "50"), ("stretch", "0", "50"), ("left", "0", "50"), ("center", "100", "150"), ("end", "200", "250"), ("flex-end", "200", "250"), ("right", "200", "250"),
        ("space-between", "0", "250"), ("space-around", "50", "200"), ("space-evenly", "66.67", "183.33"), ("center; gap: 10px", "95", "155"), ("space-between; gap: 10px", "0", "250"),
        ("center; direction: rtl", "150", "100"), ("start; direction: rtl", "250", "200"), ("left; direction: rtl", "50", "0"), ("right; direction: rtl", "250", "200"), ("space-between; direction: rtl", "250", "0"),
    ])
    func theRowIsAligned(value: String, a: String, b: String) {
        let page: GridPage = two("justify-content: \(value)")
        #expect(lefts(page) == [a, b])
        expectSettled(page)
    }

    // CSS Box Alignment 3 §4.3: without free space the spreading values start at the start.
    @Test(arguments: [("center", "-50", "150"), ("end", "-100", "100"), ("space-between", "0", "200"), ("space-around", "0", "200"), ("space-evenly", "0", "200"), ("normal", "0", "200")])
    func aRowThatIsTooWide(value: String, a: String, b: String) {
        #expect(lefts(two("justify-content: \(value)", "#a, #b { flex: 0 0 200px }")) == [a, b])
    }

    @Test(arguments: [("space-between", "0"), ("space-around", "125"), ("space-evenly", "125"), ("center", "125")])
    func aSingleItem(value: String, left: String) {
        #expect(page("<div id=\"a\" class=\"s\"></div>", box: "justify-content: \(value)").rect("a") == "\(left) 0 50 20")
        #expect(page("", box: "justify-content: \(value)").rect("grid") == "0 0 300 0")
    }

    // MARK: - Across the row

    // CSS Flexbox 1 §8.3 and §9.4
    @Test(arguments: [
        ("", "0 0 50 100", "50 0 50 40"), ("align-items: stretch", "0 0 50 100", "50 0 50 40"), ("align-items: center", "0 45 50 10", "50 30 50 40"), ("align-items: start", "0 0 50 10", "50 0 50 40"), ("align-items: flex-end", "0 90 50 10", "50 60 50 40"), ("align-items: end; height: 30px", "0 20 50 10", "50 -10 50 40"),
        ("height: auto", "0 0 50 40", "50 0 50 40"), ("height: auto; align-items: center", "0 15 50 10", "50 0 50 40"), ("height: auto; min-height: 60px; align-items: center", "0 25 50 10", "50 10 50 40"), ("height: auto; max-height: 20px", "0 0 50 20", "50 0 50 40"),
    ])
    func theItemsAreAlignedInTheRow(box: String, a: String, b: String) {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div><div id=\"b\" class=\"t\"></div>", box: "height: 100px; \(box)")
        #expect(page.rects("a b") == [a, b])
        expectSettled(page)
    }

    @Test(arguments: [
        ("align-self: center", "0 45 50 10"), ("align-self: end", "0 90 50 10"), ("align-self: auto", "0 0 50 10"), ("align-self: stretch", "0 0 50 100"), ("align-self: stretch; max-height: 30px", "0 0 50 30"), ("align-self: stretch; margin: 5px 0 15px", "0 5 50 80"), ("align-self: stretch; height: 7px", "0 0 50 7"),
        ("align-self: stretch; padding: 3px; border: 1px solid red", "0 0 58 100"), ("align-self: center; margin-top: 10px", "0 50 50 10"),
    ])
    func anItemHasItsOwnAlignment(css: String, expected: String) {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div>", "#a { \(css) }", box: "height: 100px; align-items: start")
        #expect(page.rect("a") == expected)
        expectSettled(page)
    }

    // CSS Flexbox 1 §9.8: a stretched item has that height for its own items.
    @Test func aStretchedItemPassesItsHeightOn() {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div><div id=\"b\" class=\"t\"></div><div id=\"g\"><p id=\"p\">x</p></div>", "#a { display: flex; align-items: center } #b { height: 90px } #g { display: grid; }")
        #expect(page.rect("in") == "0 40 50 10")
        #expect(page.rect("p").hasSuffix(" 90"))
        page.setStyle("b", "height", "30px")
        #expect(page.rect("in") == "0 10 50 10")
        expectSettled(page)
        page.setStyle("b", "height", "5px")
        #expect(page.tree.height(page.box("grid")) < 30)
        expectSettled(page)
    }

    @Test func looseTextIsCentred() {
        let page: GridPage = page("text<div id=\"b\" class=\"t\"></div>", box: "align-items: center; justify-content: center")
        let text: LayoutID = page.tree.childrenIDs(of: page.box("grid"))[0]
        #expect(abs((page.tree.y(text) - page.tree.y(page.box("grid"))) - (40 - page.tree.height(text)) / 2) < 0.01)
        expectSettled(page)
    }

    // MARK: - Automatic margins

    // CSS Flexbox 1 §8.1: they take the free space before the row is aligned.
    @Test(arguments: [
        ("#b { margin-left: auto }", "0 0 50 20", "250 0 50 40"), ("#a { margin-right: auto }", "0 0 50 20", "250 0 50 40"), ("#a { margin-left: auto }", "200 0 50 20", "250 0 50 40"), ("#a, #b { margin: 0 auto }", "50 0 50 20", "200 0 50 40"), ("#a { margin: auto }", "100 40 50 20", "250 0 50 40"), ("#a { margin-top: auto }", "0 80 50 20", "50 0 50 40"),
        ("#b { margin-left: auto; margin-right: 10px }", "0 0 50 20", "240 0 50 40"), ("#b { margin-left: auto; flex: 1 }", "0 0 50 20", "50 0 250 40"), ("#a, #b { flex: 0 0 200px } #b { margin-left: auto }", "0 0 200 20", "200 0 200 40"), ("#a { margin: auto 0; height: 120px }", "0 0 50 120", "50 0 50 40"), ("#b { margin-left: auto } #grid { direction: rtl }", "250 0 50 20", "200 0 50 40"), ("#b { margin-right: auto } #grid { direction: rtl }", "250 0 50 20", "0 0 50 40"),
    ])
    func anAutomaticMarginTakesTheSpace(css: String, a: String, b: String) {
        let page: GridPage = two("height: 100px; justify-content: normal", css)
        #expect(page.rects("a b") == [a, b])
        expectSettled(page)
        #expect(two("height: 100px; justify-content: center; align-items: end", "#b { margin-left: auto; margin-bottom: auto }").rects("a b") == ["0 80 50 20", "250 0 50 40"])
    }

    // MARK: - Replaced elements

    // CSS Flexbox 1 §9.4: an automatic height is stretched for them too.
    @Test(arguments: ["<input id=\"x\">", "<button id=\"x\">Go</button>", "<iframe id=\"x\" style=\"width: 40px\"></iframe>", "<img id=\"x\" style=\"width: 40px\">"])
    func aReplacedElementIsStretchedAndAligned(html: String) {
        let page: GridPage = page("\(html)<div id=\"b\"></div>", "input, button, iframe { padding: 0; border: 0 } #b { width: 9px; height: 200px }")
        #expect(page.rect("x").hasSuffix(" 200"), "\(page.rect("x"))")
        page.setStyle("x", "margin", "10px 0 30px")
        #expect(page.rect("x").hasSuffix(" 160"))
        page.setStyle("b", "height", "250px")
        #expect(page.rect("x").hasSuffix(" 210"))
        expectSettled(page)
        page.setStyle("b", "height", "1px")
        #expect(page.tree.height(page.box("grid")) < 200)
        expectSettled(page)
        page.setStyle("b", "height", "200px")
        page.setStyle("x", "margin", "0")
        page.setStyle("grid", "align-items", "center")
        let rect: Rect = page.tree.selfRect(page.box("x"))
        let box: Rect = page.tree.selfRect(page.box("grid"))
        #expect(rect.bottom - rect.top < 200)
        #expect(abs((rect.top + rect.bottom) - (box.top + box.bottom)) < 0.01)
        expectSettled(page)
    }

    // MARK: - Boxes out of the flow

    // CSS Flexbox 1 §4.1: an absolute child stands where it would as the only item.
    @Test(arguments: [
        ("", "0 0 50 20"), ("justify-content: center", "125 0 50 20"), ("justify-content: end; align-items: end", "250 80 50 20"), ("align-items: center; justify-content: space-between", "0 40 50 20"), ("justify-content: space-around", "125 0 50 20"), ("direction: rtl", "250 0 50 20"), ("justify-content: end; direction: rtl", "0 0 50 20"),
    ])
    func anAbsoluteChildFollowsTheAlignment(box: String, expected: String) {
        for position: String in ["static", "relative"] {
            let page: GridPage = page("<div id=\"a\" class=\"s\"></div><div id=\"x\" class=\"s\"></div>", "#x { position: absolute }", box: "height: 100px; position: \(position); \(box)")
            #expect(page.rect("x") == expected)
            expectSettled(page)
            page.setStyle("grid", "height", "200px")
            expectSettled(page)
            page.setStyle("grid", "width", "200px")
            expectSettled(page)
            page.setStyle("grid", "justify-content", "center")
            expectSettled(page)
            for display: String in ["block", "flex", "grid", "flex"] {
                page.setStyle("grid", "display", display)
                expectSettled(page)
            }
        }
    }

    @Test func anAbsoluteChildFitsItsContents() {
        let page: GridPage = page("<div id=\"x\"><div id=\"in\"></div></div>", "#x { position: absolute; align-self: center; margin-left: 10px }", box: "height: 100px; justify-content: center; align-items: end")
        #expect(page.rect("x") == "130 45 50 10")
        page.setStyle("in", "height", "30px")
        #expect(page.rect("x") == "130 35 50 30")
        page.setStyle("x", "top", "3px")
        page.setStyle("grid", "position", "relative")
        #expect(page.rect("x") == "130 3 50 30")
        expectSettled(page)
    }

    // MARK: - Changes

    @Test(arguments: [
        ("grid", "justify-content", ["center", "space-between", "normal"]), ("grid", "align-items", ["center", "end", "normal"]), ("a", "align-self", ["end", "center", "auto"]), ("a", "margin", ["auto", "0 auto", "0"]), ("b", "height", ["90px", "5px"]), ("grid", "height", ["200px", "auto"]), ("grid", "min-height", ["200px", "0"]), ("in", "height", ["70px", "3px"]), ("q", "align-self", ["center", "auto"]), ("q", "height", ["50px", "auto"]), ("u", "height", ["50px", "auto"]), ("u", "margin", ["auto", "0"]),
        ("grid", "display", ["block", "flex", "grid", "flex"]), ("grid", "flex-direction", ["column", "row"]),
    ])
    func aChangeCanBeTakenBack(id: String, property: String, values: [String]) {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div>loose<input id=\"q\"><button id=\"u\">Go</button><div id=\"b\" class=\"t\"></div>")
        for value: String in values {
            page.setStyle(id, property, value)
            expectSettled(page)
        }
    }
}
