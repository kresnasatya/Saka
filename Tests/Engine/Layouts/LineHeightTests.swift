import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LineHeightTests {
    private nonisolated static let word: String = "<span id=x>word</span>"

    private static func page(_ html: String, _ css: String) -> BoxPage {
        return BoxPage(html, "body { font: 16px 'Courier New'; } span, b { display: inline; } \(css)")
    }

    private static func measure(_ page: BoxPage) throws -> [CGFloat] {
        let js: JSRuntime = JSRuntime(frame: page.page.frame)
        page.page.frame.setJSRuntime(js)
        let text: String? = js.evaluate("var o = document.getElementById('c').getBoundingClientRect(), r = document.getElementById('x').getBoundingClientRect(); [o.height, r.top - o.top, r.height].join()")
        return try #require(text).split(separator: ",").compactMap({ Double($0).map({ CGFloat($0) }) })
    }

    private static func isClose(_ found: [CGFloat], _ expected: [CGFloat]) -> Bool {
        return found.count == expected.count && zip(found, expected).allSatisfy({ abs($0 - $1) < 0.7 })
    }

    // CSS 2.1 §10.8.1: height of the block, then top and height of the text.
    @Test(arguments: [
        (word, "", [18, 0, 18]), (word, "#c { line-height: 1.6; }", [25.6, 3.7, 18]), (word, "#c { line-height: 1.6; } #x { font-size: 32px; }", [51.2, 7.5, 36.2]),
        (word, "#c { line-height: 40px; }", [40, 10.9, 18]), (word, "#c { line-height: 10px; }", [10, -4, 18]), (word, "#c { line-height: 0; }", [0, -9, 18]), (word, "#c { line-height: 10px; } #x { line-height: 40px; }", [40, 10.9, 18]),
        ("a \(word)", "#c { line-height: 40px; } #x { line-height: 10px; }", [40, 10.9, 18]), ("a \(word)", "#x { line-height: 40px; }", [40, 10.9, 18]), ("a<br>\(word)", "#c { line-height: 40px; }", [80, 50.9, 18]),
        ("<span style='line-height: 40px; padding: 0 1px'><b id=x style='line-height: 10px'>a</b></span>", "", [40, 10.9, 18]), ("<span style='line-height: 40px'>b<b id=x style='line-height: 10px'>a</b></span>", "", [40, 10.9, 18]),
        (word, "#c { line-height: 40px; } #x { padding: 3px; }", [40, 7.9, 24]), (String(repeating: "word ", count: 30) + word, "#c { line-height: 30px; }", [120, 95.9, 18]), ("a\(word)", "#c { line-height: 30px; } #x { font-size: 24px; }", [32.1, 1.4, 27.2]),
        ("<p>one</p><p id=x>two</p>", "#c { line-height: 2; }", [64, 32, 32]), ("<div id=x style='display: inline-block'>a</div>", "#c { line-height: 40px; }", [40, 0, 40]),
        ("<div style='display: flex'><div id=x>a</div></div>", "#c { line-height: 40px; }", [40, 0, 40]), ("<div style='float: left; width: 50px; height: 60px'></div><span id=x>a<br>b</span>", "#c { line-height: 30px; }", [60, 5.9, 48]),
    ] as [(String, String, [CGFloat])])
    func aLineTakesTheRoomItIsGiven(html: String, css: String, expected: [CGFloat]) throws {
        let page: BoxPage = Self.page(html, css)
        let found: [CGFloat] = try Self.measure(page)
        #expect(Self.isClose(found, expected), "\(found)")
        page.expectSettled()
    }

    // Quirks Mode §3.3
    @Test(arguments: [("<!DOCTYPE html>", [40, 10.9, 18]), ("", [10, -4, 18])] as [(String, [CGFloat])])
    func anElementAroundTheTextCountsToo(doctype: String, expected: [CGFloat]) throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "\(doctype)<html><body><div id=c><span style='line-height: 40px'><b id=x style='line-height: 10px'>a</b></span></div></body></html>",
            rules: "html, body, div { display: block; } #c { font: 16px/10px 'Courier New'; }"
        )
        let line: LayoutID = try #require(page.tree.liveIDs.first(where: { page.tree.isLine($0) }))
        #expect(page.tree.height(line) == expected[0])
    }

    @Test(arguments: [
        ("c", "line-height", "30px"), ("c", "line-height", "0"), ("c", "line-height", "normal"), ("c", "font-size", "30px"), ("s", "line-height", "50px"), ("s", "font-size", "30px"), ("s", "padding", "0 2px"), ("x", "line-height", "3"), ("x", "font-size", "9px"),
        ("c", "font", "20px/2 serif"), ("c", "width", "60px"), ("i", "line-height", "70px"), ("c", "zoom", "2"),
    ])
    func aChangeGivesTheSameLinesAsANewPage(id: String, property: String, value: String) throws {
        for doctype in ["", "<!DOCTYPE html>"] {
            for extra in ["", "<img width=5 height=9>", "<div id=i style='display: inline-block'>i</div>"] {
                let page: LayoutTestPage = LayoutTestPage(
                    html: "\(doctype)<html><body><div id=c style='line-height: 1.5'>one two <span id=s>three <b id=x>four five</b> <i>six</i></span> seven<br>eight \(extra) nine</div><p>end</p></body></html>",
                    rules: "html, body, div, p { display: block; margin: 0; } #c { width: 200px; }"
                )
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

    // CSS Overflow 3 §2.1: text that reaches out of its line is part of what the block paints.
    @Test func textTallerThanItsLineIsPainted() throws {
        let page: BoxPage = Self.page("<p id=p>word</p>", "p { line-height: 0; }")
        let box: LayoutID = try page.box("p")
        let ink: InkExtent = try #require(page.page.tree[block: box].paint.ink)
        #expect(page.page.tree.height(box) == 0)
        #expect(ink.top < page.page.tree.y(box) - 8 && ink.bottom > page.page.tree.y(box) + 8)
    }
}
