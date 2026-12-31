import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.11
@Suite(.serialized)
@MainActor
struct TextAreaTests {
    private static let html: String = "<form id=f><textarea id=t name=t>one\ntwo</textarea><input id=i name=i value=ab><p id=p>x</p></form>"
    private static let setup: String = "var log = [], t = document.getElementById('t'), i = document.getElementById('i'); document.addEventListener('input', function (e) { log.push(e.target.id + e.isTrusted); });"

    // MARK: - Typing

    @Test func typedTextGoesIntoTheValueAndNotIntoThePage() throws {
        let page: LayoutTestPage = Self.page()
        try Self.focus("t", page)
        for key: String in ["!", "é", "字"] { page.tab.type(key) }
        page.tab.tap("Enter")
        page.tab.type("x")
        #expect(Self.value("[t.value, t.defaultValue, t.textContent, t.innerHTML, t.childNodes.length, t.shadowRoot, log.join()].join('|')", page) == "one\ntwo!é字\nx|one\ntwo|one\ntwo|one\ntwo|1||\(Array(repeating: "ttrue", count: 5).joined(separator: ","))")
    }

    @Test func backspaceTakesTheLastCharacterAway() throws {
        let page: LayoutTestPage = Self.page(#"<textarea id=t>a👍🏽</textarea><input id=i value="ab">"#)
        for id: String in ["t", "i"] {
            try Self.focus(id, page)
            for _: Int in 0..<3 { page.tab.tap("Backspace") }
        }
        #expect(Self.value("[t.value === '', i.value === '', log.join()].join()", page) == "true,true,ttrue,ttrue,itrue,itrue")
    }

    @Test func enterInAnInputStillSendsTheForm() throws {
        let page: LayoutTestPage = Self.page()
        _ = Self.value("var sent = 0; document.addEventListener('submit', function (e) { sent += 1; e.preventDefault(); }); ''", page)
        try Self.focus("t", page)
        page.tab.tap("Enter")
        #expect(Self.value("String(sent)", page) == "0")
        try Self.focus("i", page)
        page.tab.tap("Enter")
        #expect(Self.value("[sent, i.value].join()", page) == "1,ab")
    }

    @Test(arguments: ["readonly", "disabled"])
    func aLockedFieldKeepsItsText(attribute: String) throws {
        let page: LayoutTestPage = Self.page("<textarea id=t \(attribute)>a</textarea><input id=i value=a \(attribute)>")
        for id: String in ["t", "i"] {
            try Self.focus(id, page)
            page.tab.type("b")
            page.tab.tap("Backspace")
        }
        #expect(Self.value("[t.value, i.value, log.length].join()", page) == "a,a,0")
    }

    @Test func aPageCanStopAKey() throws {
        let page: LayoutTestPage = Self.page()
        _ = Self.value("t.addEventListener('keydown', function (e) { e.preventDefault(); }); ''", page)
        try Self.focus("t", page)
        page.tab.type("x")
        page.tab.tap("Backspace")
        #expect(Self.value("t.value", page) == "one\ntwo")
    }

    @Test(arguments: ["checkbox", "radio", "submit", "button", "file", "range", "color"])
    func aFieldWithoutTextTakesNoKeys(type: String) throws {
        let page: LayoutTestPage = Self.page("<textarea id=t></textarea><input id=i type=\(type) value=a>")
        try Self.focus("i", page)
        page.tab.type("b")
        page.tab.tap("Backspace")
        #expect(Self.value("i.getAttribute('value')", page) == "a")
    }

    @Test func aClickGivesItTheFocusAndKeepsItsText() throws {
        let page: LayoutTestPage = Self.page()
        let point: Point = page.textPoint("two", offset: 1)
        page.tab.click(x: point.x, y: point.y)
        page.tab.type("!")
        #expect(Self.value("[document.activeElement === t, t.value].join()", page) == "true,one\ntwo!")
    }

    @Test func theTabKeyReachesIt() {
        let page: LayoutTestPage = Self.page()
        page.tab.advanceTab()
        #expect(Self.value("document.activeElement.id", page) == "t")
    }

    // MARK: - Scripts

    @Test(arguments: [
        ("t.value = 'a\\r\\nb\\rc'; t.value", "a\nb\nc"), ("t.value = null; t.value", ""), ("t.value = 5; [t.value, t.textLength, t.type].join()", "5,1,textarea"),
        ("t.defaultValue = 'new'; t.value", "new"), ("t.value = 'mine'; t.defaultValue = 'new'; [t.value, t.textContent].join()", "mine,new"),
        ("t.value = 'mine'; t.cloneNode(false).value", "mine"), ("t.cloneNode(true).value", "one\ntwo"), ("t.cloneNode(false).value", ""),
        ("t.value = 'mine'; new FormData(document.getElementById('f')).get('t')", "mine"), ("document.createElement('textarea').value", ""),
        ("[t.rows, t.cols, (t.rows = 5, t.getAttribute('rows')), (t.setAttribute('cols', '0'), t.cols)].join()", "2,20,5,20"),
        ("t.value = 'mine'; [t.childNodes.length, t.firstChild.data, document.querySelectorAll('br').length].join()", "1,one\ntwo,0"),
    ])
    func aScriptReadsAndSetsTheValue(code: String, expected: String) {
        #expect(Self.value(code, Self.page()) == expected)
    }

    // HTML §13.2.6.4.7
    @Test(arguments: [("\na", "a"), ("\n\na", "\na"), ("a\n", "a\n"), ("&lt;b>&amp;", "<b>&"), ("<b>x</b>", "<b>x</b>")])
    func theFirstLineBreakOfTheMarkupDoesNotCount(markup: String, expected: String) {
        #expect(Self.value("t.value", Self.page("<textarea id=t>\(markup)</textarea><input id=i>")) == expected)
    }

    // MARK: - Showing it

    // HTML §15.5.17
    @Test func itIsAsLargeAsItsRowsAndColumns() throws {
        let page: LayoutTestPage = Self.page("<textarea id=t></textarea><textarea id=i rows=4 cols=40></textarea>")
        let sizes: String = try #require(Self.value("var a = t.getBoundingClientRect(), b = i.getBoundingClientRect(); var edge = 6; [Math.round((b.height - edge) / (a.height - edge) * 10), Math.round((b.width - edge - 8) / (a.width - edge - 8) * 10), a.width > 100, a.height > 25].join()", page))
        #expect(sizes == "20,20,true,true")
    }

    @Test func theTextIsShownWithItsLineBreaks() throws {
        let page: LayoutTestPage = Self.page()
        _ = Self.value("t.value = 'aa\\nbb  cc'; ''", page)
        page.frame.render()
        let first: Point = page.textPoint("aa", offset: 0)
        let second: Point = page.textPoint("bb  cc", offset: 0)
        #expect(second.y > first.y)
        #expect(second.x == first.x)
    }

    @Test func longTextFollowsTheCaret() throws {
        let page: LayoutTestPage = Self.page()
        try Self.focus("t", page)
        for _: Int in 0..<10 { page.tab.tap("Enter") }
        page.frame.render()
        let box: NodeID = try #require(page.firstElement(id: "t")?.id)
        let layout: LayoutID = try #require(page.tree.primaryLayout(for: box))
        #expect(page.tree.blockScrollRange(layout) > 0)
        #expect(page.laidOut.scrollOffset(layout) == page.tree.blockScrollRange(layout))
    }

    @Test func theCaretIsOnTheNewLine() throws {
        let page: LayoutTestPage = Self.page("<textarea id=t rows=5>ab</textarea><input id=i>")
        try Self.focus("t", page)
        let end: Point = try Self.caret(page)
        page.tab.tap("Enter")
        let next: Point = try Self.caret(page)
        page.tab.tap("Enter")
        let last: Point = try Self.caret(page)
        #expect(next.x < end.x && next.y > end.y)
        #expect(last.x == next.x && abs((last.y - next.y) - (next.y - end.y)) < 0.01)
        for _: Int in 0..<4 { page.tab.tap("Backspace") }
        let start: Point = try Self.caret(page)
        #expect(start.x == next.x && start.y == end.y)
    }

    // MARK: - Helpers

    private static func page(_ html: String = html) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setStyleRules(defaultStyleSheet)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: setup)
        page.frame.setNeedsRender()
        page.frame.render()
        return page
    }

    private static func focus(_ id: String, _ page: LayoutTestPage) throws {
        page.frame.focusElement(page.firstElement(id: id))
    }

    private static func value(_ code: String, _ page: LayoutTestPage) -> String? {
        return page.frame.js.evaluate(code)
    }

    private static func caret(_ page: LayoutTestPage) throws -> Point {
        page.frame.render()
        let box: NodeID = try #require(page.firstElement(id: "t")?.id)
        let layout: LayoutID = try #require(page.tree.primaryLayout(for: box))
        var items: [DisplayOp] = []
        CommittedGeometry.read({ page.tree.blockPaintCaret(layout, scrolledBy: page.laidOut.scrollOffset(layout), into: &items) })
        guard items.count == 1, case .line(let from, _, _, _) = items[0] else { throw CaretMissing() }
        return from
    }

    private struct CaretMissing: Error {}
}
