import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexWrapTests {
    private static let four: String = "<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div><div id=\"c\" class=\"s\"></div><div id=\"d\" class=\"s\"></div>"

    private func page(_ content: String, _ css: String = "", box: String = "") -> GridPage {
        return GridPage(content, css: "html, body, div, p { margin: 0; padding: 0; } .s { width: 100px; height: 20px; } #in { width: 80px; height: 10px; } \(css)", box: "display: flex; flex-wrap: wrap; \(box)")
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    private func tops(_ page: GridPage, _ ids: String) -> [String] {
        return page.rects(ids).map({ String($0.split(separator: " ")[1]) })
    }

    // MARK: - Lines

    // CSS Flexbox 1 §9.3 and §9.7: each line shares its own space.
    @Test(arguments: [
        ("", "", ["0 0 100 20", "100 0 100 20", "200 0 100 20", "0 20 100 20"], "40"), ("gap: 10px", "", ["0 0 100 20", "110 0 100 20", "0 30 100 20", "110 30 100 20"], "50"), ("row-gap: 5px", "", ["0 0 100 20", "100 0 100 20", "200 0 100 20", "0 25 100 20"], "45"), ("row-gap: 10%", "", ["0 0 100 20", "100 0 100 20", "200 0 100 20", "0 20 100 20"], "40"),
        ("width: 250px", "", ["0 0 100 20", "100 0 100 20", "0 20 100 20", "100 20 100 20"], "40"), ("", ".s { flex-grow: 1 }", ["0 0 100 20", "100 0 100 20", "200 0 100 20", "0 20 300 20"], "40"), ("", ".s { flex: 1 }", ["0 0 75 20", "75 0 75 20", "150 0 75 20", "225 0 75 20"], "20"), ("", ".s { width: 160px }", ["0 0 160 20", "0 20 160 20", "0 40 160 20", "0 60 160 20"], "80"),
        ("", "#a { width: 400px }", ["0 0 300 20", "0 20 100 20", "100 20 100 20", "200 20 100 20"], "40"), ("", ".s { margin: 0 10px }", ["10 0 100 20", "130 0 100 20", "10 20 100 20", "130 20 100 20"], "40"), ("", "#b { height: 50px }", ["0 0 100 20", "100 0 100 50", "200 0 100 20", "0 50 100 20"], "70"), ("justify-content: center", "", ["0 0 100 20", "100 0 100 20", "200 0 100 20", "100 20 100 20"], "40"),
        ("direction: rtl", "", ["200 0 100 20", "100 0 100 20", "0 0 100 20", "200 20 100 20"], "40"), ("", "#d { margin-left: auto }", ["0 0 100 20", "100 0 100 20", "200 0 100 20", "200 20 100 20"], "40"), ("", "#b { min-width: 250px }", ["0 0 100 20", "0 20 250 20", "0 40 100 20", "100 40 100 20"], "60"),
    ] as [(String, String, [String], String)])
    func theItemsWrap(box: String, css: String, expected: [String], height: String) {
        let page: GridPage = page(Self.four, css, box: box)
        #expect(page.rects("a b c d") == expected)
        #expect(page.rect("grid").hasSuffix(" \(height)"))
        expectSettled(page)
    }

    @Test func tagsMoveWhenTheWindowGetsNarrower() {
        let page: GridPage = page(Self.four, box: "width: auto")
        for (width, tops): (CGFloat, [String]) in [(800, ["0", "0", "0", "0"]), (340, ["0", "0", "0", "20"]), (150, ["0", "20", "40", "60"]), (800, ["0", "0", "0", "0"])] {
            page.page.frame.setViewport(width: width, height: 600)
            page.page.frame.setNeedsViewportResize()
            page.page.frame.render()
            #expect(self.tops(page, "a b c d") == tops, "\(width)")
            expectSettled(page)
        }
    }

    // CSS Flexbox 1 §9.4: an item is stretched to the height of its line.
    @Test func anItemIsAsTallAsItsLine() {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div><div id=\"b\" class=\"s\"></div><div id=\"c\"><p style=\"width: 200px; height: 30px\"></p></div>")
        #expect(page.rects("a b c") == ["0 0 80 20", "80 0 100 20", "0 20 200 30"])
        page.setStyle("b", "height", "60px")
        #expect(page.rects("a b c") == ["0 0 80 60", "80 0 100 60", "0 60 200 30"])
        page.setStyle("grid", "height", "130px")
        #expect(page.rects("a b c") == ["0 0 80 80", "80 0 100 60", "0 80 200 50"])
        expectSettled(page)
    }

    // MARK: - Aligning the lines

    // CSS Flexbox 1 §8.4 and CSS Box Alignment 3 §4.3
    @Test(arguments: [
        ("height: 100px", "0", "50"), ("height: 100px; align-content: stretch", "0", "50"), ("height: 100px; align-content: start", "0", "20"), ("height: 100px; align-content: flex-start", "0", "20"), ("height: 100px; align-content: center", "30", "50"), ("height: 100px; align-content: end", "60", "80"), ("height: 100px; align-content: flex-end", "60", "80"),
        ("height: 100px; align-content: space-between", "0", "80"), ("height: 100px; align-content: space-around", "15", "65"), ("height: 100px; align-content: space-evenly", "20", "60"), ("height: 100px; align-items: center", "15", "65"), ("height: 100px; align-items: end", "30", "80"), ("min-height: 100px; align-content: end", "60", "80"),
        ("height: 30px", "0", "20"), ("height: 30px; align-content: center", "-5", "15"), ("height: 30px; align-content: end", "-10", "10"), ("height: 30px; align-content: space-between", "0", "20"), ("height: 100px; row-gap: 10%; align-content: start", "0", "30"),
    ])
    func theLinesAreAligned(box: String, first: String, last: String) {
        let page: GridPage = page(Self.four, box: box)
        #expect(tops(page, "a d") == [first, last])
        expectSettled(page)
    }

    // CSS Flexbox 1 §8.4: it does nothing in a box that cannot wrap, and works for one line in a box that can.
    @Test(arguments: [("", "80"), ("align-content: start", "0"), ("align-content: center", "40"), ("flex-wrap: nowrap; align-content: center", "80")])
    func aSingleLine(box: String, top: String) {
        let page: GridPage = page("<div id=\"a\" class=\"s\"></div>", box: "height: 100px; align-items: end; \(box)")
        #expect(tops(page, "a") == [top])
        expectSettled(page)
    }

    // MARK: - Lines from bottom to top

    // CSS Flexbox 1 §5.2
    @Test(arguments: [
        ("", "20", "0"), ("height: 100px", "80", "30"), ("height: 100px; align-content: flex-start", "80", "60"), ("height: 100px; align-content: start", "20", "0"), ("height: 100px; align-content: flex-end", "20", "0"), ("height: 100px; align-content: end", "80", "60"), ("height: 100px; align-content: center", "50", "30"), ("height: 100px; align-content: space-between", "80", "0"),
        ("height: 100px; align-items: start", "50", "0"), ("height: 100px; align-items: flex-end", "50", "0"), ("height: 100px; align-items: end", "80", "30"), ("height: 100px; align-items: center", "65", "15"), ("row-gap: 5px", "25", "0"),
    ])
    func wrapReverseTurnsTheLinesAround(box: String, first: String, last: String) {
        let page: GridPage = page(Self.four, box: "flex-wrap: wrap-reverse; \(box)")
        #expect(tops(page, "a d") == [first, last])
        #expect(page.rect("b").hasPrefix("100 "))
        expectSettled(page)
    }

    @Test func aLimitedItemStandsAtTheBottomOfItsReversedLine() {
        let page: GridPage = page("<div id=\"a\"><div id=\"in\"></div></div><input id=\"q\">", "#a { max-height: 30px } #q { max-height: 40px; width: 50px; padding: 0; border: 0 }", box: "flex-wrap: wrap-reverse; height: 100px")
        #expect(page.rects("a q") == ["0 70 80 30", "80 60 50 40"])
        expectSettled(page)
    }

    // MARK: - Widths of a whole flex box

    // CSS Flexbox 1 §9.9.1
    @Test(arguments: [("300px", "180"), ("150px", "150"), ("60px", "100")])
    func aFloatedBoxThatWraps(space: String, width: String) {
        let page: GridPage = page("<div id=\"f\"><div id=\"a\" class=\"s\"></div><div id=\"in\"></div></div>", "#f { float: left; display: flex; flex-wrap: wrap }", box: "display: block; width: \(space)")
        #expect(page.rect("f").split(separator: " ")[2] == Substring(width))
        expectSettled(page)
    }
}
