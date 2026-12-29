import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS 2.1 §9.2.4: an inline-block is a block box inside, and one piece of a line outside.
@Suite(.serialized)
@MainActor
struct InlineBlockTests {
    private static let rules: String = """
        #r { width: 300px; font-family: monospace; font-size: 16px; }
        bdi { display: inline-block; } p { margin: 0; }
        """

    private func page(_ html: String, css: String = "") -> BoxPage {
        return BoxPage("<div id=r>\(html)</div>", Self.rules + css)
    }

    private func expect(_ page: BoxPage, _ id: String, _ wanted: [CGFloat], sourceLocation: SourceLocation = #_sourceLocation) throws {
        let found: [CGFloat] = try page.place(id, in: "r")
        #expect(zip(found, wanted).allSatisfy({ abs($0 - $1) < 1 }), "\(id): \(found) is not \(wanted)", sourceLocation: sourceLocation)
    }

    private func height(_ page: BoxPage) throws -> CGFloat {
        return page.page.tree.height(try page.box("r"))
    }

    @Test(arguments: [
        ("a <bdi id=x>bb</bdi> c", [19, 0, 19, 18], 18),
        ("a<bdi id=x style='padding:4px 10px;border:2px solid;margin:3px 5px 6px 7px'>bb</bdi>c", [16.6, 3, 43.2, 30], 39),
        ("a <bdi id=x>b<br>c</bdi> d", [19.2, 0, 9.6, 36], 36),
        ("a <bdi id=x style='width:100px'>bb cc dd ee ff gg hh</bdi> z", [19.2, 0, 100, 54.4], 54.4),
        ("a <bdi id=x style='box-sizing:border-box;width:100px;padding:20px'></bdi>", [19.2, 0, 100, 40], 45),
        ("a<bdi id=x>  b  </bdi>c", [9.6, 0, 9.6, 18], 18),
        ("a <bdi id=x><img width=30 height=50></bdi> b", [19.2, 0, 30, 50], 54),
    ] as [(String, [CGFloat], CGFloat)])
    func aBoxStandsInTheLine(html: String, place: [CGFloat], total: CGFloat) throws {
        let page: BoxPage = page(html)
        page.expectSettled()
        try expect(page, "x", place)
        #expect(abs(try height(page) - total) < 1)
    }

    // CSS 2.1 §10.8.1
    @Test(arguments: [
        ("a <bdi id=x style='width:60px;height:40px'></bdi> c", [19.2, 0, 60, 40], 45),
        ("a <bdi id=x style='overflow:hidden;padding:5px'>b</bdi> d", [19.2, 0, 19.6, 28], 33),
        ("a <bdi id=x style='margin-bottom:-8px;height:30px;width:9px'></bdi> b", [19.2, 0, 9, 30], 27),
        ("a <bdi id=x style='padding-bottom:10px'>b<br>c</bdi> <bdi id=y>d</bdi>", [19.2, 0, 9.6, 46], 46),
    ] as [(String, [CGFloat], CGFloat)])
    func aBoxStandsOnTheBaselineOfItsLastLine(html: String, place: [CGFloat], total: CGFloat) throws {
        let page: BoxPage = page(html)
        page.expectSettled()
        try expect(page, "x", place)
        #expect(abs(try height(page) - total) < 1)
    }

    @Test func theBoxesOfALineShareABaseline() throws {
        let page: BoxPage = page("a <bdi id=x style='min-width:80px'>b</bdi> <bdi id=y style='max-width:30px'>ccc cc</bdi> d")
        page.expectSettled()
        try expect(page, "x", [19.2, 18, 80, 18])
        try expect(page, "y", [108.8, 0, 30, 36])
    }

    // CSS 2.1 §10.1: a percentage is of the block around the line.
    @Test func twoHalvesShareALineOnlyWithoutASpace() throws {
        let glued: BoxPage = page("<bdi id=x style='width:50%'>a</bdi><bdi id=y style='width:50%'>b</bdi>")
        try expect(glued, "y", [150, 0, 150, 18])
        glued.expectSettled()
        let apart: BoxPage = page("<bdi id=x style='width:50%'>a</bdi> <bdi id=y style='width:50%'>b</bdi>")
        try expect(apart, "y", [0, 18, 150, 18])
        apart.expectSettled()
    }

    // CSS 2.1 §10.3.9
    @Test(arguments: [
        ("aaaaaaaaaaaaaaaaaaaaaaaa <bdi id=x>bbbb bbbb</bdi> c", [0, 18, 86.4, 18]),
        ("aaaaaaaaaa <bdi id=x>bbbbbbbbbbbbbbbbb bbbbbbbbbbbbbbbbbbb</bdi> c", [0, 18, 300, 36]),
    ] as [(String, [CGFloat])])
    func aBoxMovesToTheNextLineBeforeItBreaksItsOwn(html: String, place: [CGFloat]) throws {
        let page: BoxPage = page(html)
        page.expectSettled()
        try expect(page, "x", place)
    }

    @Test func aBoxHoldsBlocksAndOtherBoxes() throws {
        let blocks: BoxPage = page("a <bdi id=x><p>b</p><p id=y style='margin:5px'>c</p></bdi> d")
        try expect(blocks, "x", [19.2, 0, 19.6, 46])
        try expect(blocks, "y", [24.2, 23, 9.6, 18])
        blocks.expectSettled()
        let nested: BoxPage = page("a <bdi id=x>b <bdi id=y style='padding:6px'>c</bdi> e</bdi> d")
        try expect(nested, "x", [19.2, 0, 60, 30])
        try expect(nested, "y", [38.4, 0, 21.6, 30])
        nested.expectSettled()
    }

    @Test func theLineMovesItsBoxes() throws {
        let page: BoxPage = page("<p id=t></p>a <bdi id=x><p id=y>b</p></bdi>")
        try page.set("r", "text-align", "right")
        page.expectSettled()
        try expect(page, "x", [290.4, 0, 9.6, 18])
        try expect(page, "y", [290.4, 0, 9.6, 18])
        try page.set("r", "text-align", "center")
        try page.set("t", "height", "40px")
        page.expectSettled()
        try expect(page, "y", [155.2, 40, 9.6, 18])
    }

    @Test func aBoxFollowsItsOwnChanges() throws {
        let page: BoxPage = page("a <bdi id=x>b <bdi id=y>c</bdi></bdi> <b id=z>d</b>")
        for (id, property, value): (String, String, String) in [
            ("y", "padding", "7px"), ("x", "margin", "4px"), ("x", "margin-bottom", "20px"), ("y", "width", "120px"), ("x", "overflow", "hidden"),
            ("r", "width", "150px"), ("x", "font-size", "20px"), ("y", "display", "inline"), ("y", "display", "inline-block"),
            ("x", "display", "block"), ("x", "display", "inline-block"), ("x", "float", "right"), ("x", "float", "none"), ("r", "width", "300px"),
            ("r", "direction", "rtl"), ("y", "position", "absolute"), ("y", "position", "static"), ("x", "display", "none"),
        ] {
            try page.set(id, property, value)
            page.expectSettled()
        }
    }

    // CSS 2.1 §10.1: the box is the containing block of the absolute boxes in it.
    @Test func anAbsoluteBoxFollowsTheBoxAroundIt() throws {
        let page: BoxPage = page(
            "<p id=t></p>aaa <bdi id=x style='position:relative'>b<p id=y></p></bdi>",
            css: "#y { position: absolute; left: 3px; top: 100%; width: 10px; height: 500px; }"
        )
        try expect(page, "y", [41.4, 18, 10, 500])
        try page.set("t", "height", "30px")
        page.expectSettled()
        try expect(page, "y", [41.4, 48, 10, 500])
    }

    @Test func copiedTextRunsThroughABox() throws {
        let page: BoxPage = page("aa <bdi>bb cc</bdi>dd <bdi><p>ee</p><p>ff</p></bdi>")
        let text: PageText = PageText(tree: page.page.tree)
        let start: Point = page.page.textPoint("aa", offset: 0)
        let end: Point = page.page.textPoint("ff", offset: 2)
        let first: Engine.TextRange = try #require(text.range(of: .character, atX: start.x, y: start.y))
        let last: Engine.TextRange = try #require(text.range(of: .character, atX: end.x, y: end.y))
        let span: TextSpan = try #require(text.span(covering: [first, last]))
        #expect(text.string(in: span) == "aa bb ccdd ee\nff")
    }

    @Test(arguments: ["float: left", "display: flex", "display: table"])
    func theBoxAroundIsAsWideAsItsBoxes(css: String) throws {
        let page: BoxPage = page("<div id=f><p id=x>a <bdi style='padding:0 10px'>bb</bdi><bdi style='width:50px'></bdi></p></div>", css: "#f { \(css); } #x { width: auto; }")
        #expect(abs(try page.place("x", in: "r")[2] - (css.contains("flex") || css.contains("float") || css.contains("table") ? 108.4 : 300)) < 1)
        page.expectSettled()
    }

    // CSS 2.1 §10.6.7
    @Test func aBoxHoldsTheFloatsInIt() throws {
        let page: BoxPage = page("a <bdi id=x><p id=f>b</p>cc</bdi>", css: "#x { width: 60px; } #f { float: left; width: 20px; height: 50px; }")
        page.expectSettled()
        try expect(page, "x", [19.2, 0, 60, 50])
        try page.set("f", "height", "70px")
        page.expectSettled()
        try expect(page, "x", [19.2, 0, 60, 70])
        try page.set("f", "display", "none")
        page.expectSettled()
        try expect(page, "x", [19.2, 0, 60, 18])
        try page.set("f", "display", "block")
        try page.set("f", "float", "none")
        page.expectSettled()
        try expect(page, "x", [19.2, 0, 60, 88])
    }

    @Test func aBoxStandsBesideAFloat() throws {
        let page: BoxPage = page("<p id=f></p>a <bdi id=x style='width:100%;height:20px'></bdi>", css: "#f { float: left; width: 100px; height: 30px; }")
        page.expectSettled()
        try expect(page, "x", [0, 30, 300, 20])
        try page.set("x", "width", "50%")
        page.expectSettled()
        try expect(page, "x", [119.2, 0, 150, 20])
    }
}
