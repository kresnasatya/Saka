import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS Display 3 §2.6: inline-flex, inline-grid and inline-table boxes are one piece of a line outside.
@Suite(.serialized)
@MainActor
struct InlineContainerTests {
    private static let rules: String = """
        #r { width: 300px; font-family: monospace; font-size: 16px; } p, div { display: block; margin: 0; }
        .f { display: inline-flex; } .g { display: inline-grid; } .t { display: inline-table; border-spacing: 0; } .b { display: inline-block; }
        .row { display: table-row; } .cell { display: table-cell; } .cap { display: table-caption; }
        """

    private func page(_ box: String, css: String = "") -> BoxPage {
        return BoxPage("<div id=r><bdi class=b id=y>a</bdi> \(box) z</div>", Self.rules + css)
    }

    private func expect(_ page: BoxPage, _ id: String, _ wanted: [CGFloat], sourceLocation: SourceLocation = #_sourceLocation) throws {
        let found: [CGFloat] = try page.place(id, in: "r")
        #expect(zip(found, wanted).allSatisfy({ abs($0 - $1) < 1 }), "\(id): \(found) is not \(wanted)", sourceLocation: sourceLocation)
    }

    private func check(_ box: String, word: CGFloat, _ place: [CGFloat]) throws {
        let page: BoxPage = page(box)
        page.expectSettled()
        try expect(page, "x", place)
        let top: CGFloat = try page.place("y", in: "r")[1]
        #expect(abs(top - word) < 1, "the word is at \(top)")
    }

    // CSS Flexbox 1 §8.5
    @Test(arguments: [
        ("", "<p>b</p><p>c</p>", 0, [19.2, 0, 19.2, 18]),
        ("", "text <b>x</b>", 0, [19.2, 0, 48, 18]),
        ("gap:8px;padding:4px 10px", "<p>b</p><p>c<br>d</p>", 4, [19.2, 0, 47.2, 44]),
        ("margin:3px 5px 6px 7px;padding:4px 10px;border:2px solid;gap:9px", "<p>q</p>c", 9, [26.2, 3, 52.2, 30]),
        ("align-items:center", "<p>b</p><p>c<br>d<br>e</p>", 18, [19.2, 0, 19.2, 54]),
        ("height:60px;align-items:end", "<p>b</p>", 42, [19.2, 0, 9.6, 60]),
        ("overflow:hidden", "<p>b</p>", 0, [19.2, 0, 9.6, 18]),
        ("width:50px;height:30px", "", 17, [19.2, 0, 50, 30]),
        ("", "<p style='height:30px;width:20px'></p><p>b</p>", 17, [19.2, 0, 29.6, 30]),
        ("width:50%", "<p>b</p>", 0, [19.2, 0, 150, 18]),
        ("flex-direction:column", "<p>b</p><p>c</p>", 0, [19.2, 0, 9.6, 36]),
        ("flex-direction:column-reverse", "<p>b</p><p style='padding-top:7px'>c</p>", 7, [19.2, 0, 9.6, 43]),
        ("flex-direction:row-reverse", "<p>b</p><p style='padding-top:20px'>c</p>", 20, [19.2, 0, 19.2, 38]),
        ("flex-wrap:wrap-reverse;width:20px", "<p style='width:15px'>b</p><p style='padding-top:7px;width:15px'>c</p>", 7, [19.2, 0, 20, 43]),
        ("direction:rtl", "<p>b</p><p style='padding-top:20px'>c</p>", 0, [19.2, 0, 19.2, 38]),
        ("", "<p style='position:absolute'>q</p><p style='padding-top:20px'>c</p>", 20, [19.2, 0, 9.6, 38]),
        ("", "<div style='display:flex;padding-top:9px'><p>b</p></div><p>b<br>c</p>", 9, [19.2, 0, 19.2, 36]),
        ("", "<bdi class=f><p style='height:20px;width:5px'></p></bdi>", 7, [19.2, 0, 5, 20]),
    ] as [(String, String, CGFloat, [CGFloat])])
    func aFlexBoxStandsOnItsFirstItem(css: String, content: String, word: CGFloat, place: [CGFloat]) throws {
        try check("<bdi class=f id=x style='\(css)'>\(content)</bdi>", word: word, place)
    }

    // CSS Grid 1 §10.6
    @Test(arguments: [
        ("gap:8px;padding:4px 10px", "<p>b</p><p>c<br>d</p>", 4, [19.2, 0, 29.6, 70]),
        ("", "text <b>x</b>", 0, [19.2, 0, 38.4, 36]),
        ("height:60px;align-items:end", "<p>b</p>", 42, [19.2, 0, 9.6, 60]),
        ("", "<p style='height:30px;width:20px'></p><p>b</p>", 17, [19.2, 0, 20, 48]),
        ("grid-template-columns:20px 20px", "<p style='order:1'>b</p><p style='padding-top:20px'>c</p>", 20, [19.2, 0, 40, 38]),
    ] as [(String, String, CGFloat, [CGFloat])])
    func aGridStandsOnItsFirstItem(css: String, content: String, word: CGFloat, place: [CGFloat]) throws {
        try check("<bdi class=g id=x style='\(css)'>\(content)</bdi>", word: word, place)
    }

    // CSS 2.1 §17.5.1 and §17.5.4
    @Test(arguments: [
        ("<bdi class=t id=x>b</bdi>", 0, [19.2, 0, 9.6, 18]),
        ("<bdi class=t id=x style='width:50%'>b</bdi>", 0, [19.2, 0, 150, 18]),
        ("<bdi class=t id=x><bdi class=row><bdi class=cell>b</bdi><bdi class=cell>c<br>d</bdi></bdi><bdi class=row><bdi class=cell>e</bdi></bdi></bdi>", 0, [19.2, 0, 19.2, 54]),
        ("<bdi class=t id=x style='border-spacing:5px;padding:3px'><bdi class=cell>b</bdi><bdi class=cell style='vertical-align:middle'>c<br>d<br>e</bdi></bdi>", 8, [19.2, 0, 40.2, 70]),
        ("<bdi class=t id=x><bdi class=cap>cap</bdi><bdi class=cell>b</bdi></bdi>", 18, [19.2, 0, 28.8, 36]),
        ("<bdi class=t id=x><bdi class=cell style='height:30px;width:20px'></bdi></bdi>", 17, [19.2, 0, 20, 30]),
        ("<table class=t id=x cellpadding=0><tr><td>b<td>c<br>d</table>", 23, [19.2, 0, 19.2, 36]),
        ("<table class=t id=x cellpadding=0><tr><td>b<td style='height:60px'>c</table>", 26, [19.2, 0, 19.2, 60]),
    ] as [(String, CGFloat, [CGFloat])])
    func aTableStandsOnItsFirstRow(box: String, word: CGFloat, place: [CGFloat]) throws {
        let html: String = box.replacingOccurrences(of: "<td", with: "<td class=cell").replacingOccurrences(of: "<tr", with: "<tr class=row")
        try check(html, word: word, place)
    }

    // CSS 2.1 §10.8.1
    @Test(arguments: [
        ("<div style='display:flex'><p>b<br>c</p></div>", 18), ("<div style='display:grid'><p>b</p><p>c</p></div>", 18),
        ("<div style='display:table'>b</div>", 0),
    ] as [(String, CGFloat)])
    func anInlineBlockFindsTheBaselineOfTheBoxesInIt(content: String, word: CGFloat) throws {
        let page: BoxPage = page("<bdi class=b id=x><p>q</p>\(content)</bdi>")
        page.expectSettled()
        #expect(abs(try page.place("y", in: "r")[1] - word) < 1)
    }

    @Test(arguments: ["inline-flex", "inline-grid", "inline-table"])
    func theBoxFollowsItsChanges(display: String) throws {
        let page: BoxPage = page("<bdi id=x><p id=p>b</p><p id=q>c <bdi id=n>d</bdi></p></bdi>", css: "#x, #n { display: \(display); }")
        for (id, property, value): (String, String, String) in [
            ("p", "padding", "7px"), ("x", "margin", "4px 9px"), ("q", "width", "120px"), ("x", "gap", "11px"), ("n", "padding", "3px"),
            ("r", "width", "150px"), ("r", "text-align", "right"), ("x", "display", "inline"), ("x", "display", display), ("x", "display", "inline-block"),
            ("x", "display", display), ("x", "display", "block"), ("x", "display", display), ("x", "float", "right"), ("x", "float", "none"),
            ("p", "order", "2"), ("n", "font-size", "25px"), ("p", "display", "none"), ("r", "width", "300px"), ("r", "direction", "rtl"), ("x", "position", "absolute"),
        ] {
            try page.set(id, property, value)
            page.expectSettled()
        }
    }

    // CSS 2.1 §9.7
    @Test(arguments: [("inline-flex", "flex"), ("inline-grid", "grid"), ("inline-table", "table"), ("inline-block", "block")])
    func aFloatKeepsItsInside(display: String, expected: String) throws {
        let page: BoxPage = page("<bdi id=x style='float:left;display:\(display)'><p>b</p></bdi>")
        page.page.frame.setJSRuntime(JSRuntime(frame: page.page.frame))
        #expect(page.page.frame.js.evaluate("getComputedStyle(document.getElementById('x')).display") == expected)
        #expect(page.page.frame.js.evaluate("var e = document.getElementById('x'); e.style.float = 'none'; getComputedStyle(e).display") == display)
    }

    @Test(arguments: ["float: left", "display: flex", "display: table"])
    func theBoxAroundIsAsWideAsItsBoxes(css: String) throws {
        let page: BoxPage = page("<div id=f style='\(css)'><p id=w>a <bdi class=f style='gap:10px'><i>b</i><i>c</i></bdi><bdi class=g style='padding:5px'>d</bdi><bdi class=t>ee</bdi></p></div>")
        #expect(abs(try page.place("w")[2] - 87.2) < 1)
        page.expectSettled()
    }
}
