import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridContentAlignmentTests {
    private func page(_ css: String = "", box: String, _ content: String = "<div id=\"a\"></div><div id=\"b\"></div>") -> GridPage {
        return GridPage(content, css: "html, body, div, p { margin: 0; padding: 0; } #a, #b { height: 20px; } .in { width: 80px; height: 10px; } \(css)", box: box)
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    private func places(_ page: GridPage, _ part: Int) -> [String] {
        return page.rects("a b").map({ String($0.split(separator: " ")[part]) })
    }

    // MARK: - Columns

    // CSS Grid 1 §10.5 and CSS Box Alignment 3 §4.3
    @Test(arguments: [
        ("normal", "0", "50"), ("stretch", "0", "50"), ("start", "0", "50"), ("flex-start", "0", "50"), ("left", "0", "50"), ("center", "100", "150"), ("end", "200", "250"), ("flex-end", "200", "250"), ("right", "200", "250"), ("space-between", "0", "250"), ("space-around", "50", "200"), ("space-evenly", "66.67", "183.33"), ("center; column-gap: 10px", "95", "155"),
        ("start; direction: rtl", "250", "200"), ("center; direction: rtl", "150", "100"), ("end; direction: rtl", "50", "0"), ("left; direction: rtl", "50", "0"), ("right; direction: rtl", "250", "200"), ("space-between; direction: rtl", "250", "0"),
    ])
    func theColumnsAreAligned(value: String, a: String, b: String) {
        let page: GridPage = page(box: "grid-template-columns: 50px 50px; justify-content: \(value)")
        #expect(places(page, 0) == [a, b])
        #expect(places(page, 2) == ["50", "50"])
        expectSettled(page)
    }

    @Test(arguments: [("center", "-50", "150"), ("end", "-100", "100"), ("space-between", "0", "200"), ("space-around", "0", "200"), ("normal", "0", "200")])
    func columnsThatAreTooWide(value: String, a: String, b: String) {
        #expect(places(page(box: "grid-template-columns: 200px 200px; justify-content: \(value)"), 0) == [a, b])
    }

    // CSS Grid 1 §11.8: only "normal" and "stretch" make automatic columns wider.
    @Test(arguments: [
        ("auto auto", "normal", "0 0 150 20", "150 0 150 20"), ("auto auto", "stretch", "0 0 150 20", "150 0 150 20"), ("auto auto", "start", "0 0 80 20", "80 0 80 20"), ("auto auto", "center", "70 0 80 20", "150 0 80 20"), ("auto 1fr", "center", "0 0 80 20", "80 0 220 20"), ("minmax(100px, auto) 50px", "end", "150 0 100 20", "250 0 50 20"),
        ("none", "center", "110 0 80 20", "110 20 80 20"), ("repeat(auto-fit, 60px)", "center", "90 0 60 20", "150 0 60 20"), ("repeat(auto-fill, 60px)", "center", "0 0 60 20", "60 0 60 20"),
    ])
    func automaticColumnsStretchOrNot(columns: String, value: String, a: String, b: String) {
        let page: GridPage = page(box: "grid-template-columns: \(columns); justify-content: \(value)", "<div id=\"a\"><div class=\"in\"></div></div><div id=\"b\"><div class=\"in\"></div></div>")
        #expect(page.rects("a b") == [a, b])
        expectSettled(page)
    }

    // CSS Grid 1 §10.5: an item over several columns also covers the space between them.
    @Test func aWideItemCoversTheSpaceBetweenItsColumns() {
        let page: GridPage = page("#a { grid-column: span 2 }", box: "grid-template-columns: 50px 50px 50px; justify-content: space-between; align-content: space-between; height: 100px")
        #expect(page.rects("a b") == ["0 0 175 20", "250 0 50 20"])
        page.setStyle("a", "grid-column", "auto")
        page.setStyle("a", "grid-row", "1 / 3")
        page.setStyle("a", "height", "auto")
        page.setStyle("b", "grid-row", "2")
        #expect(page.rect("a").hasSuffix(" 100"))
        expectSettled(page)
    }

    // MARK: - Rows

    @Test(arguments: [
        ("height: 100px", "0", "50"), ("height: 100px; align-content: stretch", "0", "50"), ("height: 100px; align-content: start", "0", "20"), ("height: 100px; align-content: center", "30", "50"), ("height: 100px; align-content: end", "60", "80"), ("height: 100px; align-content: space-between", "0", "80"), ("height: 100px; align-content: space-around", "15", "65"), ("height: 100px; align-content: space-evenly", "20", "60"),
        ("min-height: 100px; align-content: end", "60", "80"), ("height: 30px; align-content: center", "-5", "15"), ("max-height: 30px; align-content: center", "-5", "15"), ("height: 30px; align-content: space-between", "0", "20"), ("height: 100px; row-gap: 10%; align-content: start", "0", "30"), ("align-content: center", "0", "20"), ("height: 100px; place-content: center", "30", "50"),
    ])
    func theRowsAreAligned(box: String, a: String, b: String) {
        let page: GridPage = page(box: box)
        #expect(places(page, 1) == [a, b])
        expectSettled(page)
    }

    @Test func rowsThatDoNotStretchKeepTheirHeight() {
        let page: GridPage = page("#a, #b { height: auto }", box: "height: 100px; align-content: center", "<div id=\"a\"><div class=\"in\"></div></div><div id=\"b\"><div class=\"in\"></div></div>")
        #expect(page.rects("a b") == ["0 40 300 10", "0 50 300 10"])
        page.setStyle("grid", "align-content", "stretch")
        #expect(page.rects("a b") == ["0 0 300 50", "0 50 300 50"])
        page.setStyle("grid", "align-content", "end")
        #expect(page.rects("a b") == ["0 80 300 10", "0 90 300 10"])
        expectSettled(page)
    }

    @Test func anEmptyGrid() {
        #expect(page(box: "height: 50px; place-content: space-around", "").rect("grid") == "0 0 300 50")
    }

    // MARK: - Order

    // CSS Grid 1 §6.3
    @Test func theItemsArePlacedInTheirOrder() {
        let page: GridPage = page("#a { order: 1 }", box: "grid-template-columns: 50px 50px", "<div id=\"a\"></div><div id=\"b\"></div><p id=\"c\" style=\"height: 20px\"></p>")
        #expect(page.rects("a b c") == ["0 20 50 20", "0 0 50 20", "50 0 50 20"])
        page.setStyle("c", "order", "-1")
        #expect(page.rects("a b c") == ["0 20 50 20", "50 0 50 20", "0 0 50 20"])
        page.setStyle("a", "grid-area", "1 / 1")
        #expect(page.rect("a") == "0 0 50 20")
        expectSettled(page)
        let area: Rect = page.tree.selfRect(page.box("a"))
        page.setStyle("c", "grid-area", "1 / 1")
        #expect(page.laidOut.hitTest(page.tree.rootID, x: area.left + 5, y: area.top + 5)?.dom == page.element("a").id)
        page.setStyle("c", "order", "2")
        #expect(page.laidOut.hitTest(page.tree.rootID, x: area.left + 5, y: area.top + 5)?.dom == page.element("c").id)
        expectSettled(page)
    }

    // CSS Grid 1 §5.2: the order decides which columns the items make wide.
    @Test func aFloatedGridIsMeasuredInTheSameOrder() {
        let page: GridPage = page("#f { float: left; display: grid; grid-template-columns: auto auto } #a { order: 1 } #a, #c { width: 80px } #b, #d { width: 20px }", box: "display: block", "<div id=\"f\"><div id=\"a\"></div><div id=\"b\"></div><div id=\"c\"></div><div id=\"d\"></div></div>")
        #expect(page.rects("b c d a").map({ String($0.split(separator: " ")[0]) }) == ["0", "20", "0", "20"])
        #expect(page.rect("f").split(separator: " ")[2] == "100")
        expectSettled(page)
    }
}
