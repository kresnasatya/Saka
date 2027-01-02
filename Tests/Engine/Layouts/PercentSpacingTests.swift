import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS 2.1 §8.3 and §8.4: a percentage is of the width of the containing block, also at the top and at the bottom.
@Suite(.serialized)
@MainActor
struct PercentSpacingTests {
    // MARK: - Where the box is

    @Test(arguments: [
        ("<div id=x style='margin: 10%; height: 20px'></div>", "", [40, 40, 320, 20]),
        ("<div id=x style='padding: 10%; height: 20px'></div>", "", [0, 0, 400, 100]),
        ("<div id=x style='padding: 5% 10%; width: 200px; height: 20px; box-sizing: border-box'></div>", "", [0, 0, 200, 40]),
        ("<div id=x style='padding-top: 50%; height: 0'></div>", "", [0, 0, 400, 200]),
        ("<div id=x style='margin-left: -10%; height: 20px'></div>", "", [-40, 0, 440, 20]),
        ("<div id=x style='margin-left: calc(10% + 5px); padding-left: calc(5% - 50px); height: 20px'></div>", "", [45, 0, 355, 20]),
        ("<div style='margin-bottom: 5%; height: 10px'></div><div id=x style='height: 20px'></div>", "", [0, 30, 400, 20]),
        ("<div style='width: 200px'><div id=x style='margin: 10%; height: 20px'></div></div>", "", [20, 20, 160, 20]),
        ("<div style='margin: 10%; padding: 0 10%'><div id=x style='margin: 10%; height: 20px'></div></div>", "", [104, 64, 192, 20]),
        ("<div id=x style='float: left; margin: 5%; padding: 5%; width: 50px; height: 20px'></div>", "", [20, 20, 90, 60]),
        ("<div id=x style='float: right; margin-right: 10%; width: 50px; height: 20px'></div>", "", [310, 0, 50, 20]),
        ("<bdi id=x style='display: inline-block; margin: 5%; padding: 5%; width: 50px; height: 20px'></bdi>", "", [20, 20, 90, 60]),
        ("<img id=x width=40 height=30 style='display: block; margin: 5% 10%; padding: 5%'>", "", [40, 20, 80, 70]),
        ("<div id=x style='margin: 10%; height: 20px; zoom: 2'></div>", "", [40, 40, 320, 40]),
    ] as [(String, String, [CGFloat])])
    func theBlockAroundDecides(html: String, css: String, expected: [CGFloat]) throws {
        try Self.expect(html, css, expected)
    }

    // CSS Flexbox 1 §4.2, CSS Grid 1 §6.2 and CSS 2.1 §10.1
    @Test(arguments: [
        ("<div style='display: flex'><div id=x style='margin: 10%; padding: 5%; width: 50px; height: 20px'></div></div>", "", [40, 40, 90, 60]),
        ("<div style='display: flex'><div id=x style='margin-left: 10%; flex: 1; height: 20px'></div><div style='width: 100px'></div></div>", "", [40, 0, 260, 20]),
        ("<div style='display: flex; flex-direction: column'><div id=x style='margin: 10%; height: 20px'></div></div>", "", [40, 40, 320, 20]),
        ("<div style='display: flex; flex-direction: column; align-items: flex-start'><div id=x style='padding: 0 10%'>abcd</div></div>", "", [0, 0, 112, 16]),
        ("<div style='display: grid; grid-template-columns: 100px 300px'><div></div><div id=x style='margin: 10%; height: 20px'></div></div>", "", [130, 30, 240, 20]),
        ("<div style='display: grid; grid-template-columns: 100px 300px'><div></div><div id=x style='justify-self: start; padding: 0 10%'>abcd</div></div>", "", [100, 0, 92, 16]),
        ("<div style='position: relative; width: 200px; padding: 50px'><div id=x style='position: absolute; left: 0; top: 0; margin: 10%; width: 50px; height: 20px'></div></div>", "", [30, 30, 50, 20]),
        ("<div style='position: relative; width: 200px; padding: 50px'><div id=x style='position: absolute; left: 0; right: 0; top: 0; padding: 0 10%; height: 20px'></div></div>", "", [0, 0, 300, 20]),
        ("<div style='display: table; width: 400px; border-spacing: 0'><div style='display: table-row'><div id=x style='display: table-cell; padding: 5%'>ab</div></div></div>", "", [0, 0, 400, 56]),
    ] as [(String, String, [CGFloat])])
    func otherLayoutsHaveTheirOwnContainingBlock(html: String, css: String, expected: [CGFloat]) throws {
        try Self.expect(html, css, expected)
    }

    // CSS 2.1 §8.3
    @Test func anInlineBoxPushesTheTextBesideIt() throws {
        let page: BoxPage = BoxPage("<p>ab<b id=x style='margin: 0 5%; padding: 0 10%'>cd</b>ef</p>", "b { display: inline; }")
        let start: CGFloat = page.page.textPoint("ab", offset: 0).x
        #expect(abs(page.page.textPoint("cd", offset: 0).x - start - 76) < 0.01)
        #expect(abs(page.page.textPoint("ef", offset: 0).x - start - 152) < 0.01)
        page.expectSettled()
    }

    // CSS Sizing 3 §5.2.1: a percentage counts as 0 while a width is found from the content.
    @Test(arguments: [
        ("<div id=f style='float: left'><div style='padding: 0 10%'>abcdefghij</div></div>", 80),
        ("<div id=f style='float: left'><b style='margin: 0 10%'>abcd</b></div>", 32),
        ("<div id=f style='float: left'><div style='padding: 0 calc(10% - 50px)'>abcdefghij</div></div>", 80),
        ("<div id=f style='float: left'><div style='padding: 0 calc(10% + 5px)'>abcdefghij</div></div>", 90),
        ("<div id=f style='float: left'><div style='margin: 0 calc(10% - 10px)'>abcdefghij</div></div>", 60),
        ("<div style='display: flex'><div id=f><div style='margin: 0 10%'>abcd</div></div></div>", 32),
        ("<div style='display: grid; grid-template-columns: max-content'><div id=f style='margin-left: 10%'>abcdefghij</div></div>", 72),
    ] as [(String, CGFloat)])
    func aPercentageDoesNotWidenWhatFitsItsContent(html: String, width: CGFloat) throws {
        let page: BoxPage = BoxPage(html, "b { display: inline; }")
        #expect(try page.place("f")[2] == width)
        page.expectSettled()
    }

    @Test func theBodyFollowsTheWindow() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body id=b><p id=p>x</p></body></html>", rules: "html, body, p { display: block; } body { margin: 0 10%; }")
        let html: LayoutID = try #require(page.ref(of: page.node("html")).layoutID)
        let body: LayoutID = try #require(page.ref(of: page.node("b")).layoutID)
        for width: CGFloat in [800, 300, 1000] {
            page.frame.setViewport(width: width, height: 600)
            page.frame.setNeedsViewportResize()
            page.frame.render()
            #expect(abs(page.tree.width(body) - page.tree.width(html) * 0.8) < 0.001)
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page)
        }
    }

    // MARK: - Changes

    @Test(arguments: [
        ("c", "width", ["200px", "600px", "400px"]), ("a", "width", ["50%", "auto"]), ("a", "padding", ["10%", "0", "2%"]), ("a", "position", ["relative", "static"]), ("a", "border-right", ["9px solid", "0"]), ("a", "zoom", ["2", "1"]), ("a", "display", ["none", "block", "flex", "grid", "block"]),
        ("p", "margin", ["10px", "10%", "auto"]), ("p", "margin-bottom", ["20%", "0"]), ("p", "color", ["red", "blue"]), ("p", "font-size", ["30px", "16px"]), ("p", "display", ["none", "block", "inline"]), ("b", "padding", ["0 20%", "0"]), ("b", "margin-left", ["-5%", "1%"]),
        ("f", "margin", ["10%", "3px"]), ("f", "float", ["none", "right"]), ("f", "width", ["50%", "auto"]), ("g", "grid-template-columns", ["3fr 1fr", "100px 50px", "auto auto"]), ("g1", "margin", ["20%", "0"]), ("g1", "justify-self", ["center", "stretch"]), ("g", "display", ["block", "flex", "grid"]),
        ("x", "flex-direction", ["column", "row"]), ("x1", "margin", ["20%", "0"]), ("x2", "padding", ["0", "10%"]), ("x", "align-items", ["center", "stretch"]), ("x", "width", ["150px", "auto"]), ("t", "width", ["300px", "50%", "auto"]), ("t1", "padding", ["10%", "2px"]), ("t", "display", ["block", "table"]), ("t1", "display", ["inline", "table-cell", "inline-block", "table-cell"]),
        ("s", "margin", ["10%", "0"]), ("s", "position", ["static", "absolute"]), ("s", "left", ["0", "auto"]), ("i", "padding", ["10%", "0"]), ("i", "display", ["block", "inline"]), ("i", "margin", ["5% 10%", "0"]),
    ])
    func aChangeGivesTheSameAsANewLayout(id: String, property: String, values: [String]) throws {
        let page: BoxPage = BoxPage.percentSpacing()
        Self.expectSettled(page)
        for value: String in values {
            try page.set(id, property, value)
            Self.expectSettled(page)
        }
    }

    @Test(arguments: [
        [.add("p", ["id": "new", "style": "margin: 10%"], into: "a", before: "p"), .text("new", in: "new")], [.move("p", into: "g")], [.move("x1", into: "a")], [.move("g1", into: "x")], [.move("s", into: "g")], [.move("b", into: "end")], [.move("f", into: "x2")],
        [.remove("p")], [.text("changed", in: "p")], [.addText("text", into: "g")], [.markup("<b style='margin: 0 10%'>loose</b>", in: "g")], [.markup("<b style='margin: 0 10%'>loose</b>", in: "x")],
    ] as [[PageEdit]])
    func whatMovesFollowsItsNewPlace(edits: [PageEdit]) {
        let page: BoxPage = BoxPage.percentSpacing()
        page.page.apply(edits)
        Self.expectSettled(page)
    }

    @Test func aFewRandomChanges() throws {
        try RandomLayoutPage.percentSpacing.change(times: 30, seed: 3)
    }

    @Test func aStillPageDoesNoWork() throws {
        let page: BoxPage = BoxPage.percentSpacing()
        try page.set("end", "color", "red")
        profiler.reset()
        page.page.frame.setNeedsLayout()
        page.page.frame.render()
        #expect(profiler.snapshot()["layout.rebuilt"] == nil)
    }

    // MARK: - Values

    // CSSOM §9: the used value where there is a box, and the computed value otherwise.
    @Test func theStyleIsGivenBackInPixels() throws {
        let page: BoxPage = BoxPage("<div id=x style='margin: 10%; padding: 5%; width: 100px; height: 20px'><p id=p style='margin-left: inherit'>a</p></div><div style='display: none'><p id=n style='margin: 10%; padding-left: calc(5% + 1px)'>x</p></div>", "")
        #expect(page.page.style("margin-top") == "40px")
        #expect(page.page.style("margin") == "40px")
        #expect(page.page.style("padding") == "20px")
        #expect(page.page.style("width") == "100px")
        #expect(page.page.style("margin-left", of: "p") == "10px")
        #expect(page.page.style("margin-left", of: "n") == "10%")
        #expect(page.page.style("padding-left", of: "n") == "calc(5% + 1px)")
        try page.set("x", "box-sizing", "border-box")
        #expect(page.page.style("width") == "100px")
        try page.set("x", "margin", "20%")
        #expect(page.page.style("margin-top") == "80px")
        try page.set("x", "display", "none")
        #expect(page.page.style("margin-top") == "20%")
    }

    // MARK: - Helpers

    private static func expectSettled(_ page: BoxPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, within: 0.000_001, sourceLocation: sourceLocation)
    }

    private static func expect(_ html: String, _ css: String, _ expected: [CGFloat], sourceLocation: SourceLocation = #_sourceLocation) throws {
        let page: BoxPage = BoxPage(html, css)
        let outer: Rect = page.page.tree.selfRect(try page.box("c"))
        let found: Rect = try #require(page.page.frame.boundingRect(of: page.page.node("x")))
        let origin: Rect = try #require(page.page.frame.boundingRect(of: page.page.node("c")))
        let place: [CGFloat] = [found.left - origin.left, found.top - origin.top, found.right - found.left, found.bottom - found.top]
        #expect(outer.right - outer.left == 400, sourceLocation: sourceLocation)
        #expect(zip(place, expected).allSatisfy({ abs($0 - $1) < 0.01 }), "\(place)", sourceLocation: sourceLocation)
        page.expectSettled(sourceLocation: sourceLocation)
    }
}
