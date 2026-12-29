import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ListMarkerPaintTests {
    private func page(_ html: String, _ css: String = "") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser(css).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        page.frame.paint()
        return page
    }

    private func numbers(_ page: LayoutTestPage) -> [String] {
        return page.frame.displayList.compactMap({ (op: DisplayOp) -> String? in
            guard case .text(let text, _, _, _) = op, text.hasSuffix(".") else { return nil }
            return text
        })
    }

    private func shapes(_ page: LayoutTestPage) -> [String] {
        return page.frame.displayList.compactMap({ (op: DisplayOp) -> String? in
            switch op {
            case .rect, .rrect, .ring: return op.name
            default: return nil
            }
        })
    }

    private func markerRect(_ page: LayoutTestPage) -> Rect? {
        return page.frame.displayList.compactMap({ (op: DisplayOp) -> Rect? in
            switch op {
            case .rect(let rect, _), .rrect(let rect, _, _): return rect
            case .ring(let outer, _, _): return outer.rect
            case .text(let text, _, _, let rect) where text.hasSuffix(".") || text.hasPrefix("."): return rect
            default: return nil
            }
        }).last
    }

    private func block(_ id: String, _ page: LayoutTestPage) throws -> LayoutID {
        let element: ElementRef = try #require(page.firstElement(id: id))
        return try #require(page.firstBlockID(in: element))
    }

    private func set(_ page: LayoutTestPage, _ id: String, _ property: String, _ value: String) throws {
        let element: ElementRef = try #require(page.firstElement(id: id))
        setInlineStyle(element, property: property, value: value)
        page.frame.setNeedsStyle(element.ref)
        page.frame.render()
        page.frame.paint()
    }

    // MARK: - Shapes

    @Test(arguments: [("disc", ["rrect"]), ("circle", ["ring"]), ("square", ["rect"]), ("none", [])] as [(String, [String])])
    func eachTypeHasItsShape(type: String, expected: [String]) {
        #expect(shapes(page("<ul><li>text</ul>", "ul { list-style-type: \(type) }")) == expected)
    }

    @Test(arguments: ["li { display: block }", "li { display: flex }", "li { display: inline }", "li { visibility: hidden }", "ul { list-style: none }", "li { overflow: hidden }", "ul { display: none }"])
    func theseItemsHaveNone(css: String) {
        #expect(shapes(page("<ul><li>text</ul>", css)).isEmpty)
    }

    // CSS Display 3 §2.3: any element can be a list item.
    @Test func otherElementsCanHaveOne() {
        #expect(shapes(page("<div id=x>text</div>", "#x { display: list-item }")) == ["rrect"])
        #expect(shapes(page("<div id=f><p id=x>text</p></div>", "#f { display: flex } #x { display: list-item }")) == ["rrect"])
    }

    // CSS Lists 3 §3.5: the marker stands outside of the box of the item, beside its first line.
    @Test(arguments: ["disc", "circle", "square", "decimal"])
    func theMarkerStandsBesideTheFirstLine(type: String) throws {
        for (html, css): (String, String) in [("<li id=x>one two</li>", ""), ("<li id=x><p id=p>one</p><p>two</p></li>", "p { margin: 30px 0 }"), ("<li id=x><div id=f></div>text</li>", "#f { float: left; width: 9px; height: 50px }"), ("<li id=x>text</li>", "li { padding: 10px; border: 1px solid transparent }")] {
            let page: LayoutTestPage = page("<ul id=u>\(html)</ul>", "\(css) ul { list-style-type: \(type) }")
            let item: ElementRef = try #require(page.firstElement(id: "x"))
            let block: LayoutID = try #require(page.firstBlockID(in: item))
            let line: LayoutID = try #require(page.firstLineID(in: item))
            let marker: Rect = try #require(markerRect(page))
            let box: Rect = page.tree.selfRect(block)
            #expect(marker.right <= box.left && marker.left > box.left - 40, "\(html)")
            #expect(marker.top >= page.tree.y(line) - 0.01 && marker.bottom <= page.tree.y(line) + page.tree.height(line) + 0.01, "\(html)")
        }
    }

    @Test func theMarkerIsOnTheRightInRightToLeftText() throws {
        for type: String in ["disc", "decimal"] {
            let page: LayoutTestPage = page("<ul dir=rtl><li id=x>text</ul>", "ul { list-style-type: \(type) }")
            let item: ElementRef = try #require(page.firstElement(id: "x"))
            let block: LayoutID = try #require(page.firstBlockID(in: item))
            let box: Rect = page.tree.selfRect(block)
            let marker: Rect = try #require(markerRect(page))
            #expect(marker.left >= box.right && marker.right < box.right + 40)
            #expect(numbers(page).isEmpty)
        }
    }

    @Test func anEmptyItemHasAMarkerToo() {
        #expect(shapes(page("<ul><li></li><li>x</li></ul>")) == ["rrect", "rrect"])
    }

    @Test func theMarkerHasTheColorAndSizeOfTheText() throws {
        let small: LayoutTestPage = page("<ol><li id=x>text</ol>", "li { color: red; font-size: 10px }")
        let found: (BrowserColor, CGFloat)? = small.frame.displayList.lazy.compactMap({ (op: DisplayOp) -> (BrowserColor, CGFloat)? in
            guard case .text("1.", let font, let color, _) = op else { return nil }
            return (color, font.linespace)
        }).first
        let text: (color: BrowserColor, height: CGFloat) = try #require(found)
        #expect(text.color == BrowserColor(cssName: "red"))
        try set(small, "x", "font-size", "40px")
        let large: Rect = try #require(markerRect(small))
        #expect(large.bottom - large.top > 2 * text.height)
    }

    // MARK: - Numbers

    // HTML §4.4.5 and §4.4.8
    @Test(arguments: [
        ("<ol><li>a<li>b<li>c</ol>", ["1.", "2.", "3."]), ("<ol start=5><li>a<li>b</ol>", ["5.", "6."]), ("<ol start=-1><li>a<li>b<li>c</ol>", ["-1.", "0.", "1."]), ("<ol start=x><li>a</ol>", ["1."]), ("<ol start=' 7px'><li>a</ol>", ["7."]), ("<ol><li>a<li value=10>b<li>c</ol>", ["1.", "10.", "11."]), ("<ol><li value=x>a<li>b</ol>", ["1.", "2."]),
        ("<ol reversed><li>a<li>b<li>c</ol>", ["3.", "2.", "1."]), ("<ol reversed start=10><li>a<li>b</ol>", ["10.", "9."]), ("<ol reversed><li>a<li hidden>b<li>c</ol>", ["2.", "1."]), ("<ol><li>a<li hidden>b<li>c</ol>", ["1.", "2."]), ("<ol type=a><li>a<li>b</ol>", ["a.", "b."]), ("<ol><li>a<ol><li>x<li>y</li></ol></li><li>b</ol>", ["1.", "1.", "2.", "2."]),
        ("<ol><div><li>a<li>b</div><li>c</ol>", ["1.", "2.", "3."]), ("<ol start=99999999999><li>a<li>b</ol>", ["2147483647.", "2147483647."]), ("<ol start=0x5><li>a</ol>", ["0."]),
    ] as [(String, [String])])
    func theItemsAreNumbered(html: String, expected: [String]) {
        #expect(numbers(page(html)).sorted() == expected.sorted())
    }

    // MARK: - Changes

    @Test func theNumbersFollowTheList() throws {
        let page: LayoutTestPage = page("<ol id=l><li id=a>a</li><li id=b>b</li><li id=c>c</li></ol>")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        for (code, expected): (String, [String]) in [
            ("$('a').remove()", ["1.", "2."]), ("$('l').insertBefore(document.createElement('li'), $('b'))", ["1.", "2.", "3."]), ("$('l').start = 4; $('l').setAttribute('start', '4')", ["4.", "5.", "6."]), ("$('b').setAttribute('value', '9')", ["10.", "4.", "9."]), ("$('b').style.display = 'none'", ["4.", "5."]), ("$('l').setAttribute('type', 'A')", ["D.", "E."]), ("$('l').style.listStyle = 'none'", []),
        ] {
            page.frame.js.run(script: "change", code: "function $(id) { return document.getElementById(id); } \(code)")
            page.frame.render()
            page.frame.paint()
            #expect(numbers(page).sorted() == expected, "\(code)")
            expectIncrementalMatchesFull(page)
        }
    }

    @Test func hidingTheMarkersNeedsNoLayout() throws {
        let page: LayoutTestPage = page("<ul id=u><li id=a>text</li></ul>")
        profiler.reset()
        try set(page, "u", "list-style-type", "none")
        #expect(shapes(page).isEmpty)
        #expect(profiler.snapshot()["layout.visited"]?.count ?? 0 == 0)
        try set(page, "u", "list-style-type", "square")
        #expect(shapes(page) == ["rect"])
        try set(page, "a", "display", "block")
        #expect(shapes(page).isEmpty)
    }

    // MARK: - Places

    @Test func aMenuWithoutMarkersStartsAtTheEdge() throws {
        let page: LayoutTestPage = page("<ul id=u><li id=x>text</ul>", "ul { list-style: none; padding: 0; margin: 0 } li { float: left }")
        let list: LayoutID = try block("u", page)
        let item: LayoutID = try block("x", page)
        #expect(page.tree.x(item) == page.tree.x(list))
        let element: ElementRef = try #require(page.firstElement(id: "x"))
        #expect(page.tree.width(item) <= page.textWidthID(in: element))
    }

    @Test func anItemHasNoIndentOfItsOwn() throws {
        let page: LayoutTestPage = page("<ul id=u><li id=x>text</ul>")
        let list: LayoutID = try block("u", page)
        let item: LayoutID = try block("x", page)
        #expect(page.tree.x(item) == page.tree.x(list))
        #expect(page.tree.width(item) == page.tree.width(list))
        #expect(page.tree.x(list) - page.tree.selfRect(list).left == 40)
    }
}
