import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridRepeatTests {
    private static let four: String = (1...4).map({ "<p id=\"i\($0)\"></p>" }).joined()

    private func rects(_ columns: String, width: String = "300px", box: String = "", css: String = "") -> [String] {
        let page: GridPage = GridPage(Self.four, css: "p { height: 10px; } \(css)", box: "grid-template-columns: \(columns); width: \(width); \(box)")
        return page.rects("i1 i2 i3 i4")
    }

    // MARK: - Repeating

    // CSS Grid 1 §7.2.3.1
    @Test func aCountRepeatsTheColumns() {
        #expect(rects("repeat(3, 1fr)") == ["0 0 100 10", "100 0 100 10", "200 0 100 10", "0 10 100 10"])
        #expect(rects("20px repeat(1, 30px 40px) auto") == ["0 0 20 10", "20 0 30 10", "50 0 40 10", "90 0 210 10"])
    }

    // CSS Grid 1 §7.2.3.2
    @Test func automaticColumnsFillTheWidth() {
        #expect(rects("repeat(auto-fill, 90px)") == ["0 0 90 10", "90 0 90 10", "180 0 90 10", "0 10 90 10"])
        #expect(rects("repeat(auto-fill, 100px)") == ["0 0 100 10", "100 0 100 10", "200 0 100 10", "0 10 100 10"])
        #expect(rects("repeat(auto-fill, 100px)", box: "gap: 1px;") == ["0 0 100 10", "101 0 100 10", "0 11 100 10", "101 11 100 10"])
        #expect(rects("repeat(auto-fill, minmax(90px, 1fr))") == ["0 0 100 10", "100 0 100 10", "200 0 100 10", "0 10 100 10"])
        #expect(rects("repeat(auto-fill, 50%)") == ["0 0 150 10", "150 0 150 10", "0 10 150 10", "150 10 150 10"])
        #expect(rects("60px repeat(auto-fill, 50px 40px) 30px")[3] == "150 0 50 10")
        #expect(rects("repeat(auto-fill, 400px)") == ["0 0 400 10", "0 10 400 10", "0 20 400 10", "0 30 400 10"])
    }

    @Test func emptyColumnsStayOrGo() {
        #expect(rects("repeat(auto-fill, minmax(50px, 1fr))", width: "600px").last == "150 0 50 10")
        #expect(rects("repeat(auto-fit, minmax(50px, 1fr))", width: "600px").last == "450 0 150 10")
        #expect(rects("repeat(auto-fit, 50px)", width: "600px", box: "column-gap: 10px;", css: "#i4 { grid-column: 9; }").last == "180 0 50 10")
        let page: GridPage = GridPage("<p id=\"only\"></p>", css: "p { height: 10px; }", box: "grid-template-columns: repeat(auto-fit, minmax(50px, 1fr)); gap: 7px;")
        #expect(page.rect("only") == "0 0 300 10")
    }

    @Test func aGridWithoutAWidthRepeatsOnce() {
        let page: GridPage = GridPage("<div id=\"f\"><p id=\"a\"></p><p id=\"b\"></p></div>", css: "#grid { display: block; } #f { display: grid; float: left; grid-template-columns: repeat(auto-fill, 40px); } p { height: 5px; }")
        #expect(page.rects("f a b") == ["0 0 40 10", "0 0 40 5", "0 5 40 5"])
    }

    @Test func sizeRanges() {
        #expect(rects("minmax(50px, 1fr) minmax(200px, 1fr)", width: "240px").prefix(2) == ["0 0 50 10", "50 0 200 10"])
        #expect(rects("minmax(0, 1fr) minmax(0, 3fr)").prefix(2) == ["0 0 75 10", "75 0 225 10"])
        #expect(rects("minmax(100px, 50px) minmax(10%, 80px)").prefix(2) == ["0 0 100 10", "100 0 80 10"])
    }

    // MARK: - Limits

    // CSS Grid 1 §5.4
    @Test(arguments: ["repeat(1000000, 1px)", "repeat(99999999999999999999, 1px 2px)", "repeat(9000, 1px) repeat(9000, 1px)", "repeat(auto-fill, 0px)", "repeat(auto-fill, 0.0001px)"])
    func anAbsurdCountStopsAtTheLimit(columns: String) {
        let page: GridPage = GridPage(Self.four, css: "p { height: 10px; }", box: "grid-template-columns: \(columns); width: 1000000px;")
        #expect(page.tree.height(page.box("grid")) == 10)
        #expect(page.tree.inputs.style(page.element("grid").ref.id).layout.items.grid.columns.tracks.count <= GridStyle.trackLimit)
    }

    // MARK: - Changes

    @Test func cardsRearrangeWithTheWindow() {
        let page: GridPage = GridPage(Self.four, css: "p { height: 10px; }", box: "grid-template-columns: repeat(auto-fit, minmax(100px, 1fr)); width: auto;")
        let rows: [CGFloat: Int] = [1000: 1, 330: 2, 230: 2, 150: 4]
        for width: CGFloat in [1000, 330, 230, 150, 1000] {
            page.page.frame.setViewport(width: width, height: 600)
            page.page.frame.setNeedsViewportResize()
            page.page.frame.render()
            #expect(page.tree.height(page.box("grid")) == CGFloat((rows[width] ?? 0) * 10), "window \(width)")
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page.page)
        }
    }

    @Test func anEmptyColumnIsFilledAndEmptiedAgain() {
        let page: GridPage = GridPage(Self.four, css: "p { height: 10px; }", box: "grid-template-columns: repeat(auto-fit, minmax(50px, 1fr)); width: 600px;")
        let steps: [([PageEdit], CGFloat)] = [
            ([.remove("i4")], 200), ([.add("p", into: "grid"), .add("p", into: "grid")], 120), ([.style("grid-column", of: "i1", to: "7")], 120), ([.style("position", of: "i1", to: "absolute")], 150),
        ]
        for (edits, width): ([PageEdit], CGFloat) in steps {
            page.apply(edits)
            #expect(page.tree.width(page.box("i2")) == width, "\(edits)")
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page.page)
        }
    }
}
