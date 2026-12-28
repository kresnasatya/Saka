import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSSOM View §9
@Suite(.serialized)
@MainActor
struct RangeGeometryTests {
    private static let rules: String = "html { width: 600px } body, div, p { display: block } #n { width: 60px }"
    private static let html: String = "<html><head></head><body><p id=\"p\">one   two\\n three <b id=\"b\">bold</b> end</p><p id=\"q\">second</p><div id=\"n\">aaaa bbbb cccc dddd</div><div id=\"h\" style=\"display: none\">no</div></body></html>".replacingOccurrences(of: "\\n", with: "\n")
    private static let helpers: String = """
        var n = document.getElementById('n'), lines = n.firstChild, w = p.firstChild;
        function rect(range) { return range.getBoundingClientRect(); }
        function near(a, b) { return Math.abs(a - b) < 0.6; }
        function same(a, b) { return near(a.left, b.left) && near(a.top, b.top) && near(a.right, b.right) && near(a.bottom, b.bottom); }
        """

    @Test(arguments: [
        ("same(rect(make(bold, 0, bold, 4)), b.getBoundingClientRect())", "true"), ("same(rect(make(p, 1, p, 2)), b.getBoundingClientRect())", "true"), ("var r = new Range(); r.selectNode(q); same(rect(r), q.getBoundingClientRect())", "true"),
        ("var whole = rect(make(bold, 0, bold, 4)), a = rect(make(bold, 0, bold, 2)), z = rect(make(bold, 2, bold, 4)); [near(a.left, whole.left), near(a.right, z.left), near(z.right, whole.right), a.width > 0, z.width > 0].join()", "true,true,true,true,true"),
        ("var one = rect(make(w, 0, w, 3)), two = rect(make(w, 6, w, 9)), both = rect(make(w, 0, w, 9)); [one.right < two.left, near(both.left, one.left), near(both.right, two.right), one.width < both.width].join()", "true,true,true,true"),
        ("var three = rect(make(w, 11, w, 16)), two = rect(make(w, 6, w, 9)); [three.left > two.right, three.width > two.width].join()", "true,true"),
    ])
    func aPartOfATextHasItsOwnRectangle(code: String, expected: String) {
        #expect(Self.value(code) == expected)
    }

    @Test(arguments: [
        ("var c = rect(make(bold, 2, bold, 2)), a = rect(make(bold, 0, bold, 2)); [c.width, near(c.left, a.right), c.height > 0, near(c.top, a.top)].join()", "0,true,true,true"), ("var c = rect(make(w, 3, w, 3)), one = rect(make(w, 0, w, 3)); near(c.left, one.right)", "true"),
        ("var c = rect(make(second, 6, second, 6)); near(c.left, rect(make(second, 0, second, 6)).right)", "true"), ("var c = rect(make(p, 1, p, 1)); [c.x, c.y, c.width, c.height].join()", "0,0,0,0"),
    ])
    func aCaretHasAPlace(code: String, expected: String) {
        #expect(Self.value(code) == expected)
    }

    @Test(arguments: [
        ("var list = make(lines, 0, lines, 19).getClientRects(); [list instanceof DOMRectList, list.length > 1, list[1].top > list[0].top].join()", "true,true,true"), ("make(lines, 0, lines, 4).getClientRects().length", "1"), ("var all = rect(make(lines, 0, lines, 19)), list = make(lines, 0, lines, 19).getClientRects(); near(all.bottom, list[list.length - 1].bottom) && near(all.top, list[0].top)", "true"),
        ("var h = document.getElementById('h'); make(h.firstChild, 0, h.firstChild, 2).getClientRects().length", "0"), ("var loose = new Text('x'); make(loose, 0, loose, 1).getClientRects().length", "0"), ("make(note || w, 0, note || w, 0).getClientRects().length >= 0", "true"),
        ("rect(make(bold, 2, second, 3)).bottom > b.getBoundingClientRect().bottom", "true"), ("new Range().getClientRects().length", "0"),
    ])
    func eachLineHasARectangle(code: String, expected: String) {
        #expect(Self.value(code) == expected)
    }

    @Test func theTextIsLaidOutFirst() {
        #expect(Self.value("var before = rect(make(bold, 0, bold, 4)).left; w.data = 'a much longer text than before '; rect(make(bold, 0, bold, 4)).left > before") == "true")
    }

    private static func value(_ code: String) -> String? {
        return RangePage.value(helpers + code, html: html, rules: rules)
    }
}
