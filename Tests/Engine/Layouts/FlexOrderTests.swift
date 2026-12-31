import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexOrderTests {
    private static let css: String = "html, body, div, p { margin: 0; padding: 0; } .s { width: 50px; height: 20px; } #a { background-color: red } #b { background-color: green } #c { background-color: blue }"
    private static let three: String = "<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div><div id=\"c\" class=\"s\"></div>"

    private func page(_ css: String, _ content: String = Self.three, box: String = "") -> GridPage {
        return GridPage(content, css: "\(Self.css) \(css)", box: "display: flex; \(box)")
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    private func painted(_ page: GridPage) -> [String] {
        return renderSignature(page.page.frame).split(separator: "\n").filter({ $0.hasPrefix("display ") }).map({ String($0) })
    }

    // CSS Flexbox 1 §5.4
    @Test(arguments: [
        ("#a { order: 1 }", "", ["100", "0", "50"]), ("#c { order: -1 }", "", ["50", "100", "0"]), ("#a { order: 2 } #b { order: 1 }", "", ["100", "50", "0"]), ("#a, #b, #c { order: 7 }", "", ["0", "50", "100"]), ("#a { order: 1 }", "flex-direction: row-reverse", ["150", "250", "200"]), ("#a { order: 1; flex: 1 }", "", ["100", "0", "50"]),
    ])
    func theItemsAreSorted(css: String, box: String, lefts: [String]) {
        let page: GridPage = page(css, box: box)
        #expect(page.rects("a b c").map({ String($0.split(separator: " ")[0]) }) == lefts)
        expectSettled(page)
    }

    @Test func linesAndColumnsAreSortedToo() {
        #expect(page("#a { order: 1 }", box: "flex-direction: column").rects("a b c") == ["0 40 50 20", "0 0 50 20", "0 20 50 20"])
        #expect(page("#a { order: 1 }", box: "flex-wrap: wrap; width: 100px").rects("a b c") == ["0 20 50 20", "0 0 50 20", "50 0 50 20"])
    }

    @Test func looseTextHasTheOrderZero() {
        let page: GridPage = page("#a { order: -1 } #b { order: 1 }", "<div id=\"b\" class=\"s\"></div>words<div id=\"a\" class=\"s\"></div>")
        #expect(page.rect("a").hasPrefix("0 "))
        #expect(page.tree.x(page.box("b")) > page.tree.x(page.box("a")) + 60)
        expectSettled(page)
    }

    // CSS Flexbox 1 §5.4: the order counts for painting, and so for what the mouse hits.
    @Test func aLaterItemIsPaintedAbove() {
        let overlap: String = "#a { order: 1; margin-left: -30px }"
        let sorted: GridPage = page(overlap, "<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>")
        let written: GridPage = page(overlap, "<div id=\"b\" class=\"s\"></div><div id=\"a\" class=\"s\"></div>")
        #expect(painted(sorted) == painted(written))
        #expect(painted(sorted).count == 2)
        let area: Rect = sorted.tree.selfRect(sorted.box("a"))
        #expect(sorted.laidOut.hitTest(sorted.tree.rootID, x: area.left + 5, y: area.top + 5)?.dom == sorted.element("a").id)
        sorted.setStyle("a", "order", "-1")
        sorted.setStyle("a", "margin-left", "0")
        sorted.setStyle("b", "margin-left", "-30px")
        let other: Rect = sorted.tree.selfRect(sorted.box("b"))
        #expect(sorted.laidOut.hitTest(sorted.tree.rootID, x: other.left + 5, y: other.top + 5)?.dom == sorted.element("b").id)
        expectSettled(sorted)
    }

    @Test func aChangeOfTheOrderAlonePaintsAgain() {
        let page: GridPage = page("#a, #b { position: relative; margin-right: -50px }")
        let before: [String] = painted(page)
        page.setStyle("a", "order", "1")
        #expect(painted(page) != before)
        expectSettled(page)
    }

    @Test func theOrderMeansNothingOutsideOfAFlexBox() {
        let page: GridPage = page("#a { order: 1 }", box: "display: block")
        #expect(page.rects("a b c") == ["0 0 50 20", "0 20 50 20", "0 40 50 20"])
        page.setStyle("grid", "display", "flex")
        #expect(page.rects("a b c") == ["100 0 50 20", "0 0 50 20", "50 0 50 20"])
        page.setStyle("a", "order", "0")
        #expect(page.rects("a b c") == ["0 0 50 20", "50 0 50 20", "100 0 50 20"])
        expectSettled(page)
    }
}
