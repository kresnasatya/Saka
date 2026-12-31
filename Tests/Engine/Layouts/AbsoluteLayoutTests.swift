import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AbsoluteLayoutTests {
    private static let rules: String = """
        html { width: 600px; }
        html, body, div, p { display: block; margin: 0; padding: 0; }
        #c { position: relative; width: 300px; height: 200px; }
        #x { position: absolute; width: 50px; height: 20px; }
        """

    private func page(_ html: String, _ rules: String) -> LayoutTestPage {
        return LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: Self.rules + rules)
    }

    private func rect(_ page: LayoutTestPage, _ id: String) throws -> Rect {
        return page.tree.selfRect(try #require(page.firstElement(id: id)?.ref.layoutID))
    }

    private func place(_ page: LayoutTestPage, _ id: String = "x", in container: String = "c") throws -> [CGFloat] {
        let box: Rect = try rect(page, id)
        let outer: Rect = try rect(page, container)
        return [box.left - outer.left, box.top - outer.top, box.right - box.left, box.bottom - box.top]
    }

    // MARK: - The containing block

    // CSS 2.1 §10.1, case 4
    @Test(arguments: ["relative", "absolute", "fixed", "sticky"])
    func aPositionedBoxAroundItCounts(position: String) throws {
        let page: LayoutTestPage = page(#"<p>above</p><div id="c"><div><p>in</p><div id="x"></div></div></div>"#, "#c { position: \(position); } #x { left: 30px; top: 40px; }")
        #expect(try place(page) == [30, 40, 50, 20])
    }

    @Test func withoutAPositionedBoxThePageCounts() throws {
        let page: LayoutTestPage = page(#"<p>above</p><div id="c"><div id="x"></div></div>"#, "#c { position: static; } #x { left: 5px; top: 7px; }")
        #expect(try rect(page, "x") == Rect(left: 5, top: 7, right: 55, bottom: 27))
    }

    @Test func theRightEdgeOfThePageIsItsWidth() throws {
        let page: LayoutTestPage = page(#"<div id="x"></div>"#, "#x { right: 0; }")
        #expect(try rect(page, "x").right == page.tree.width(page.tree.rootID) + 2 * HSTEP)
    }

    @Test func theNearestOneCounts() throws {
        let page: LayoutTestPage = page(
            #"<div id="c"><div id="near"><div><div id="x"></div></div></div></div>"#,
            "#near { position: relative; margin: 60px 0 0 70px; width: 100px; height: 80px; } #x { left: 1px; top: 2px; }"
        )
        #expect(try place(page, in: "near") == [1, 2, 50, 20])
    }

    @Test func thePaddingBoxCountsNotTheBorder() throws {
        let page: LayoutTestPage = page(#"<div id="c"><div id="x"></div></div>"#, "#c { padding: 11px 12px 13px 14px; border: 3px solid red; } #x { left: 0; top: 0; }")
        #expect(try place(page) == [3, 3, 50, 20])
        let right: LayoutTestPage = self.page(#"<div id="c"><div id="x"></div></div>"#, "#c { padding: 11px 12px 13px 14px; border: 3px solid red; } #x { right: 0; }")
        #expect(try place(right)[0] == 3 + 14 + 300 + 12 - 50)
    }

    // CSS 2.1 §10.1, case 4: for a positioned inline box, Saka uses the block that holds the line.
    @Test func aPositionedInlineBoxLeadsToItsBlock() throws {
        let page: LayoutTestPage = page(#"<div><p id="p">text <a id="a"><span id="x"></span>link</a></p></div>"#, "#a { position: relative; } #x { left: 9px; top: 4px; }")
        #expect(try place(page, in: "p") == [9, 4, 50, 20])
    }

    // MARK: - Edges and sizes

    @Test(arguments: [
        ("left: 30px", [30, 0, 50, 20]), ("right: 30px", [220, 0, 50, 20]), ("left: 10%; top: 50%", [30, 100, 50, 20]), ("left: calc(100% - 50px)", [250, 0, 50, 20]), ("left: -9999px", [-9999, 0, 50, 20]), ("top: 100%", [0, 200, 50, 20]),
        ("left: 30px; right: 40px", [30, 0, 50, 20]), ("left: 30px; right: 40px; width: auto", [30, 0, 230, 20]), ("left: 0; width: 50%", [0, 0, 150, 20]), ("inset: 0; width: auto", [0, 0, 300, 20]),
        ("left: 10px; margin: 5px 6px 7px 8px; top: 20px", [18, 25, 50, 20]), ("right: 10px; margin: 5px 6px 7px 8px", [234, 5, 50, 20]),
        ("left: 10px; padding: 1px 2px 3px 4px; border: 5px solid red; top: 0", [10, 0, 66, 34]), ("left: 10px; right: 10px; width: auto; padding: 0 5px; border: 1px solid red; height: 18px", [10, 0, 280, 20]),
        ("right: 10px; padding: 5px; box-sizing: border-box", [240, 0, 50, 20]), ("left: 10px; top: 5px; zoom: 2", [20, 10, 100, 40]),
    ] as [(String, [CGFloat])])
    func theBoxIsPlaced(css: String, expected: [CGFloat]) throws {
        let page: LayoutTestPage = page(#"<div id="c"><div id="x"></div></div>"#, "#x { \(css) }")
        #expect(try place(page) == expected)
        expectAllLayoutFieldsClean(page.tree)
    }

    // CSS 2.1 §10.3.7: shrink-to-fit
    @Test func withoutAWidthItIsAsWideAsItsContents() throws {
        for (html, css): (String, String) in [("<div id=x>some words</div>", "left: 20px"), ("<span id=x>some words</span>", "right: 20px"), ("<div id=x><p>some words</p></div>", "")] {
            let page: LayoutTestPage = page("<div id=c>\(html)</div>", "#x { width: auto; \(css) }")
            let float: LayoutTestPage = self.page(#"<div id="f">some words</div>"#, "#f { float: left; }")
            let floated: Rect = try rect(float, "f")
            #expect(try place(page)[2] == floated.right - floated.left, "\(html)")
            if css.hasPrefix("right") { #expect(try rect(page, "x").right == rect(page, "c").right - 20) }
        }
        let narrow: LayoutTestPage = page("<div id=c><div id=x>\(Array(repeating: "word", count: 60).joined(separator: " "))</div></div>", "#x { width: auto; height: auto; left: 100px; }")
        #expect(try place(narrow)[2] <= 200)
        #expect(try place(narrow)[2] > 150)
        #expect(try place(narrow)[3] > 40)
    }

    // MARK: - Where it would have been

    @Test func oneEdgeLeavesTheOtherDirectionAlone() throws {
        let html: String = #"<div id="c"><p id="p">above</p><div id="x"></div><p id="n">below</p></div>"#
        let left: LayoutTestPage = page(html, "#x { left: 30px; }")
        #expect(try rect(left, "x").left == rect(left, "c").left + 30)
        #expect(try rect(left, "x").top == rect(left, "p").bottom)
        #expect(try rect(left, "n").top == rect(left, "p").bottom)
        let top: LayoutTestPage = page(html, "#x { top: 90px; } #c { padding-left: 25px; }")
        #expect(try place(top) == [25, 90, 50, 20])
    }

    @Test func aBadgeInALineKeepsItsPlace() throws {
        let page: LayoutTestPage = page(#"<div id="c">word <span id="x"></span> more</div>"#, "#x { top: -5px; }")
        #expect(try rect(page, "x").left == page.textPoint("more", offset: 0).x)
        #expect(try place(page)[1] == -5)
    }

    // MARK: - In other layouts

    @Test func inAGrid() throws {
        let page: LayoutTestPage = page(
            #"<div id="c"><div>a</div><div id="cell"><div id="x"></div></div><div id="y"></div></div>"#,
            "#c { display: grid; grid-template-columns: 100px 200px; } #cell { position: relative; } #x { right: 0; top: 3px; } #y { position: absolute; left: 7px; top: 8px; width: 5px; height: 5px; }"
        )
        #expect(try place(page, in: "cell") == [150, 3, 50, 20])
        #expect(try place(page, "y") == [7, 8, 5, 5])
    }

    @Test func inAFloatAndInAnotherAbsoluteBox() throws {
        let page: LayoutTestPage = page(
            #"<div id="c"><div id="f"><div id="x"><div id="deep"></div></div></div></div>"#,
            "#f { float: right; position: relative; width: 120px; height: 60px; } #x { left: 10px; top: 5px; } #deep { position: absolute; right: 2px; top: 1px; width: 4px; height: 3px; }"
        )
        #expect(try place(page, in: "f") == [10, 5, 50, 20])
        #expect(try place(page, "deep", in: "x") == [44, 1, 4, 3])
    }

    @Test func inAScrolledBoxItScrollsAlong() throws {
        let page: LayoutTestPage = page(#"<div id="c"><p>text</p><div id="x"></div><div id="tall"></div></div>"#, "#c { overflow: scroll; } #tall { height: 900px; } #x { left: 10px; top: 150px; }")
        let c: ElementRef = try #require(page.firstElement(id: "c"))
        let box: Rect = try rect(page, "x")
        page.frame.dom.side.scrollOffsets[c.id] = 100
        #expect(page.laidOut.hitTest(page.tree.rootID, x: box.left + 5, y: box.top + 5 - 100)?.dom == page.firstElement(id: "x")?.id)
    }

    @Test(arguments: [("left: 20px; width: 100%", [20, 300]), ("right: 0; width: 60px", [240, 60]), ("left: 0; right: 0; width: 60px", [0, 60])] as [(String, [CGFloat])])
    func anInputUsesTheContainingBlock(css: String, expected: [CGFloat]) throws {
        let page: LayoutTestPage = page(#"<div id="c"><p id="p"><input id="x"></p></div>"#, "#p { width: 90px; } #x { \(css) }")
        let found: [CGFloat] = try place(page)
        #expect([found[0], found[2]] == expected)
    }

    // MARK: - Painting and clicking

    @Test func itIsPaintedAndHitWhereItIs() throws {
        let page: LayoutTestPage = page(#"<div id="c"><div><div id="x"></div></div></div><p>after</p>"#, "#x { left: 200px; top: 230px; background-color: purple; }")
        page.frame.paint()
        let box: Rect = try rect(page, "x")
        #expect(page.frame.displayList.contains(where: { (op: DisplayOp) -> Bool in
            if case .rect(let rect, let color) = op { return rect == box && color == BrowserColor(cssName: "purple") }
            return false
        }))
        #expect(page.laidOut.hitTest(page.tree.rootID, x: box.left + 5, y: box.top + 5)?.dom == page.firstElement(id: "x")?.id)
    }

    @Test func aChainOfFiveThousandIsLaidOut() async {
        await #expect(processExitsWith: .success) { try await Self.layOutChain(depth: 5000) }
    }

    private static func layOutChain(depth: Int) throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<html><body>" + String(repeating: "<div>", count: depth) + "<div id=\"last\"></div></body></html>",
            rules: "html, body, div { display: block; } div { position: absolute; left: 1px; top: 1px; }"
        )
        let last: LayoutID = try #require(page.firstElement(id: "last")?.ref.layoutID)
        #expect(page.tree.x(last) == CGFloat(depth + 1))
        #expect(page.tree.y(last) == CGFloat(depth + 1))
    }
}
