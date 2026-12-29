import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LineStrutTests {
    private static let rules: String = """
        html, body, div, p, pre { display: block; margin: 0; padding: 0; } ul { padding: 0; } body { font: 16px 'Courier New'; } #c { width: 400px; }

        """

    private static func page(_ html: String, _ css: String, doctype: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "\(doctype)<html><body><div id=c>\(html)</div></body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser(rules + css).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        return page
    }

    private static func measure(_ page: LayoutTestPage) throws -> [CGFloat] {
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        let text: String? = js.evaluate("""
            var o = document.getElementById('c').getBoundingClientRect(), x = document.getElementById('x'), r = x && x.getBoundingClientRect();
            (x ? [o.height, r.top - o.top, r.height] : [o.height]).join()
            """)
        return try #require(text).split(separator: ",").compactMap({ Double($0).map({ CGFloat($0) }) })
    }

    private static func isClose(_ found: [CGFloat], _ expected: [CGFloat]) -> Bool {
        return found.count >= expected.count && zip(found, expected).allSatisfy({ abs($0 - $1) < 1 })
    }

    // CSS 2.1 §10.8.1 and Quirks Mode §3.3: height of the block, then top and height of "x", first in a new page and then in an old one.
    @Test(arguments: [
        ("<span id=x>word</span>", "#c{line-height:160%}#x{font-size:32px}", [29.8, -5.3, 36.2], [25.6, -5.3, 36.2]),
        ("<span id=x>word</span>", "#c{line-height:40px}#x{line-height:10px}", [40, 10.9, 18.1], [10, -4.1, 18.1]),
        ("<span style='line-height:40px'><b id=x style='line-height:10px'>a</b></span>", "", [40, 10.9, 18.1], [10, -4.1, 18.1]),
        ("<span style='font-size:32px'><b id=x style='font-size:16px'>a</b></span>", "", [37, 13.7, 18.1], [18, -0.1, 18.1]),
        ("<span id=x>word</span>", "#x{font-size:10px}", [18, 4.9, 11.3], [11, -0.2, 11.3]),
        ("<div id=x style='display:inline-block;line-height:20px'>a</div>", "#c{line-height:40px}", [40, 10, 20], [20, 0, 20]),
        ("<table cellspacing=0 cellpadding=0><tr><td id=x>a</table>", "#c{line-height:1.5}", [24, 0, 24], [18, 0, 18]),
        ("<img id=x width=5 height=5>", "", [18, 8.2, 5], [5, 0, 5]),
        ("<img id=x width=5 height=50>", "", [54.7, 0, 50], [50, 0, 50]),
        ("<img id=x width=5 height=5>", "#c{line-height:0}", [5, 0, 5], [5, 0, 5]),
        ("<img id=x width=5 height=5>", "#c{line-height:40px}", [40, 19.2, 5], [5, 0, 5]),
        ("<img id=x width=5 height=50>", "#c{line-height:40px}", [65.7, 0, 50], [50, 0, 50]),
        ("a<img id=x width=5 height=5>", "", [18, 8.2, 5], [18, 8.2, 5]),
        ("a<img id=x width=5 height=50>", "", [54.7, 0, 50], [54.7, 0, 50]),
        ("<img id=x width=5 height=5><br>a", "", [36, 8.2, 5], [23, 0, 5]),
        ("a<br><br>b", "", [54], [54]),
        ("<br>", "", [18], [18]),
        ("a<br>", "", [18], [18]),
        ("<br><br>", "", [36], [36]),
        ("<span></span>", "", [0], [0]),
        ("<span id=x style='padding:3px'></span>", "", [18, -3.1, 24.1], [18, -3.1, 24.1]),
        ("<span id=x style='padding:3px 0'></span>", "", [0], [0]),
        ("<span id=x style='margin-left:3px'></span>", "", [18, -0.1, 18.1], [0]),
        ("<span id=x style='border:1px solid'></span>", "#c{line-height:40px}", [40, 9.9, 20.1], [40, 9.9, 20.1]),
        ("<span style='line-height:40px'><img id=x width=5 height=5></span>", "", [40, 19.2, 5], [5, 0, 5]),
        ("<span style='line-height:40px;padding-left:1px'><img id=x width=5 height=5></span>", "", [40, 19.2, 5], [40, 19.2, 5]),
        ("<span style='line-height:40px'><br></span>", "", [40], [40]),
        ("a<span style='line-height:40px'><br></span>b", "", [58], [36]),
        ("<div style='font-size:10px'><span id=x style='font-size:10px'>a</span></div>", "", [11, -0.2, 11.3], [11, -0.2, 11.3]),
        ("<div id=x style='display:inline-block;width:5px;height:50px'></div>", "", [54.7, 0, 50], [50, 0, 50]),
        ("<div id=x style='display:inline-block;width:5px;height:5px'></div>", "", [18, 8.2, 5], [5, 0, 5]),
        ("<div id=x style='display:inline-block;width:5px;height:5px'></div>", "#c{line-height:0}", [5, 0, 5], [5, 0, 5]),
        ("<img style='display:block' id=x width=5 height=5>", "", [5, 0, 5], [5, 0, 5]),
        ("<div style='display:flex'><img id=x width=5 height=5></div>", "", [5, 0, 5], [5, 0, 5]),
        ("<div style='display:grid'><img id=x width=5 height=5></div>", "", [5, 0, 5], [5, 0, 5]),
        ("<img id=x style='float:left' width=5 height=5>a", "", [18, 0, 5], [18, 0, 5]),
        ("<img id=x style='float:left' width=5 height=5>", "", [0, 0, 5], [0, 0, 5]),
        ("<b id=x style='position:absolute'>a</b>", "", [0, 0, 18], [0, 0, 18]),
        ("<pre style='margin:0;font:inherit'>a\n\nb</pre>", "", [54], [54]),
        ("<pre style='margin:0;font:inherit'>a\n</pre>", "", [18], [18]),
        ("  ", "", [0], [0]),
        ("&nbsp;", "", [18], [18]),
        ("<table cellspacing=0 cellpadding=0><tr><td id=x><img width=5 height=5></table>", "", [18, 0, 18], [5, 0, 5]),
        ("<table cellspacing=0 cellpadding=0><tr><td><a href=#><img id=x width=5 height=5></a></table>", "", [18, 8.2, 5], [5, 0, 5]),
        ("<div style='display:flex'><span id=x style='font-size:10px'>a</span></div>", "", [11, 0, 11], [11, 0, 11]),
        ("a<span id=x style='font-size:10px'>b</span>", "", [18, 4.9, 11.3], [18, 4.9, 11.3]),
        ("<canvas id=x width=5 height=5></canvas>", "", [18, 8.2, 5], [5, 0, 5]),
        ("<iframe id=x width=5 height=5 style='border:0'></iframe>", "", [18, 8.2, 5], [5, 0, 5]),
        ("<p id=x></p>", "", [0, 0, 0], [0, 0, 0]),
        ("a<div>b</div><img id=x width=5 height=5>", "", [54, 44.2, 5], [41, 36, 5]),
        ("<b><img id=x width=5 height=5></b>", "", [18, 8.2, 5], [5, 0, 5]),
        ("<img id=x width=5 height=5> <img width=5 height=7>", "", [18, 8.2, 5], [18, 8.2, 5]),
        ("<span style='font-size:30px'><img id=x width=5 height=5></span>", "", [34, 20, 5], [5, 0, 5]),
        ("<div style='text-align:right'><span id=x style='padding:3px'></span></div>", "", [18, -3.1, 24.1], [18, -3.1, 24.1]),
        ("<img width=5 height=5> <img width=5 height=5>", "", [18], [18]),
        (" <img width=5 height=5> ", "", [18], [5]),
        ("<img width=5 height=5> <br><img width=5 height=5>", "", [36], [10]),
        ("<b style='line-height:40px'><img width=5 height=5> </b><img width=5 height=5>", "", [40], [40]),
        ("<b style='line-height:40px'><img width=5 height=5></b> <img width=5 height=5>", "", [40], [18]),
        ("<br>a", "br{line-height:80px}", [98], [98]),
        ("<img width=5 height=5> <span style='font-size:10px'>a</span>", "", [18], [18]),
        ("<i style='font-size:10px'>a</i> <i style='font-size:10px'>b</i>", "", [18], [18]),
        ("<span style='padding:3px'>a<br></span>", "", [18], [18]),
        ("<span style='padding:3px'>a<br></span>b", "", [36], [36]),
        ("<ul style='margin:0'><li><img width=5 height=5></ul>", "", [18], [18]),
        ("<ul style='margin:0;line-height:40px'><li style='line-height:30px'><img width=5 height=5></ul>", "", [30], [30]),
        ("a<br>\n<br>b", "", [54], [54]),
        ("<img width=5 height=5><br><img width=5 height=5> <img width=5 height=5>", "#c{line-height:30px}", [60], [35]),
        ("<div style='display:inline-block'><br></div>", "", [18], [18]),
        ("<span><img width=5 height=5></span>", "span{font-size:40px;border-left:1px solid}", [45], [45]),
        ("<img width=150 height=5> <img width=150 height=5> <img width=150 height=5> <img width=150 height=5> ", "", [36], [36]),
        ("a <span id=x style='padding:3px'><br>b</span>", "", [36, -3, 42.1], [36, -3, 42.1]),
        ("a <span id=x style='padding:3px'><br></span>", "", [18, -3, 24.1], [18, -3, 24.1]),
        ("<span id=x style='border:1px solid'><br><br></span>", "", [36], [36]),
        ("<i id=x style='padding:3px'><br><b>a</b></i>", "", [36, -3, 42.1], [36, -3, 42.1]),
    ] as [(String, String, [CGFloat], [CGFloat])])
    func aLineIsAsTallAsItsStrut(html: String, css: String, standard: [CGFloat], old: [CGFloat]) throws {
        for (doctype, expected) in [("<!DOCTYPE html>", standard), ("", old)] {
            let page: LayoutTestPage = Self.page(html, css, doctype: doctype)
            let found: [CGFloat] = try Self.measure(page)
            #expect(Self.isClose(found, expected), "\(doctype) \(found)")
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page)
        }
    }

    // HTML §13.2.6.4.1
    @Test func aPageWithATransitionalDoctypeHasOldLines() throws {
        let doctype: String = "<!DOCTYPE html PUBLIC '-//W3C//DTD XHTML 1.0 Transitional//EN' 'http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd'>"
        #expect(Self.isClose(try Self.measure(Self.page("<img id=x width=5 height=5>", "", doctype: doctype)), [5, 0, 5]))
        #expect(Self.isClose(try Self.measure(Self.page("<table cellspacing=0 cellpadding=0><tr><td id=x>a</table>", "#c { line-height: 1.5; }", doctype: doctype)), [24, 0, 24]))
    }

    @Test(arguments: [
        ("c", "line-height", "30px"), ("c", "line-height", "0"), ("c", "font-size", "30px"), ("s", "line-height", "50px"), ("s", "padding", "0 2px"), ("s", "font-size", "9px"), ("r", "line-height", "3"), ("i", "height", "40px"), ("i", "display", "block"),
        ("c", "width", "30px"), ("c", "display", "list-item"), ("b", "line-height", "70px"), ("s", "display", "none"), ("c", "text-align", "right"), ("e", "padding", "4px"), ("e", "line-height", "60px"), ("n", "padding", "4px"), ("n", "line-height", "60px"),
    ])
    func aChangeGivesTheSameLinesAsANewPage(id: String, property: String, value: String) throws {
        let contents: [String] = [
            "<span id=s><img id=i width=5 height=9></span> <img width=5 height=5><br id=r><br>", "one<br id=r><br><span id=s>two<br></span>three", "<i id=e style='border-left: 1px solid'></i><br id=r><div id=b style='display: inline-block; width: 5px; height: 5px'></div>",
            "<b id=n style='padding-left: 1px'><i></i></b>", "<b id=n><i></i></b><br>",
            "<div style='float: left; width: 20px; height: 30px'></div><span id=s><img id=i width=5 height=9> <img width=5 height=9></span>",
        ]
        for (doctype, html) in contents.flatMap({ [("", $0), ("<!DOCTYPE html>", $0)] }) {
            let page: LayoutTestPage = Self.page(html, "", doctype: doctype)
            guard let element: ElementRef = page.firstElement(id: id) else { continue }
            for value in [value, "", value] {
                setInlineStyle(element, property: property, value: value)
                page.frame.setNeedsStyle(element.ref)
                page.frame.render()
                expectAllLayoutFieldsClean(page.tree)
                expectIncrementalMatchesFull(page)
            }
        }
    }
}
