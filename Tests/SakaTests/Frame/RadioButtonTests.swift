import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.5.1.16
@Suite(.serialized)
@MainActor
struct RadioButtonTests {
    private static let html: String = """
        <form id="f"><input id="a" type="radio" name="n" value="va"><input id="b" type="RADIO" name="n" value="vb" checked><label for="c" id="l">word</label><input id="c" type="radio" name="n" value="vc"><input id="d" type="radio" name="m" checked></form><p id="p">out</p>
        """
    private static let setup: String = """
        var log = [], [a, b, c, d] = ['a', 'b', 'c', 'd'].map(function (id) { return document.getElementById(id); });
        ['click', 'input', 'change'].forEach(function (type) { document.addEventListener(type, function (event) { if (event.target.id !== 'l') log.push(type + ':' + event.target.id + ':' + event.target.checked); }); });
        function state() { return [a, b, c, d].filter(function (r) { return r.checked; }).map(function (r) { return r.id; }).join(''); }
        """

    @Test(arguments: [("a", "ad|click:a:true,input:a:true,change:a:true"), ("b", "bd|click:b:true"), ("c", "cd|click:c:true,input:c:true,change:c:true")])
    func aClickChecksIt(id: String, expected: String) throws {
        let page: LayoutTestPage = Self.page()
        try Self.click(id, page)
        #expect(Self.result(page) == expected)
        #expect(page.frame.js.evaluate("[a.value, b.value, c.value].join()") == "va,vb,vc")
        #expect(page.frame.focus == nil)
    }

    @Test func aLabelChecksIt() throws {
        let page: LayoutTestPage = Self.page()
        let point: Point = page.textPoint("word", offset: 1)
        page.tab.click(x: point.x, y: point.y)
        #expect(Self.result(page) == "cd|click:c:true,input:c:true,change:c:true")
    }

    @Test(arguments: [
        ("a.onclick = function (e) { e.preventDefault(); }; a.click()", "bd"), ("b.onclick = function (e) { e.preventDefault(); }; b.click()", "bd"), ("b.checked = false; a.onclick = function (e) { e.preventDefault(); }; a.click()", "d"),
        ("a.onclick = function (e) { b.name = 'other'; e.preventDefault(); }; a.click()", "d"), ("a.onclick = function (e) { b.remove(); e.preventDefault(); }; a.click()", "d"),
    ])
    func aCanceledClickPutsTheOldOneBack(code: String, expected: String) {
        let page: LayoutTestPage = Self.page()
        page.frame.js.run(script: "test", code: code)
        #expect(page.frame.js.evaluate("state()") == expected)
        #expect(page.frame.js.evaluate("String(log.some(function (x) { return x.startsWith('change'); }))") == "false")
    }

    @Test func aLooseRadioIsCheckedWithoutAChangeEvent() {
        let page: LayoutTestPage = Self.page()
        #expect(page.frame.js.evaluate("var r = document.createElement('input'), n = 0; r.type = 'radio'; r.onchange = function () { n++; }; r.click(); r.checked + ',' + n") == "true,0")
    }

    @Test func tabsMadeOfRadiosWork() throws {
        let page: LayoutTestPage = Self.page(rules: "#p { color: blue } form:has(#a:checked) + p { color: red } #a:checked ~ label { color: red }")
        try Self.click("a", page)
        page.frame.render()
        #expect(try #require(page.firstElement(id: "p")).style.computed.text.color == BrowserColor(cssName: "red"))
        #expect(try #require(page.firstElement(id: "l")).style.computed.text.color == BrowserColor(cssName: "red"))
        try Self.click("b", page)
        page.frame.render()
        #expect(try #require(page.firstElement(id: "p")).style.computed.text.color == BrowserColor(cssName: "blue"))
    }

    @Test(arguments: [("type=\"radio\"", "unchecked"), ("type=\"radio\" checked", "checked"), ("type=\"checkbox\" checked", "checked"), ("type=\"CHECKBOX\"", "unchecked"), ("", "textbox")])
    func aScreenReaderHearsItsState(attributes: String, expected: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<input id=\"i\" \(attributes)>", rules: "")
        #expect(AccessibilityNode(node: try #require(page.firstElement(id: "i")).ref).role == expected)
    }

    @Test func aScreenReaderHearsANewState() throws {
        let page: LayoutTestPage = Self.page()
        try Self.click("a", page)
        #expect(AccessibilityNode(node: try #require(page.firstElement(id: "a")).ref).role == "checked")
        #expect(AccessibilityNode(node: try #require(page.firstElement(id: "b")).ref).role == "unchecked")
    }

    // MARK: - Helpers

    private static func page(rules: String = "") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "form, p { display: block } \(rules)")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setup", code: setup)
        return page
    }

    private static func click(_ id: String, _ page: LayoutTestPage) throws {
        let input: ElementRef = try #require(page.firstElement(id: id))
        let box: Rect = page.tree.selfRect(try #require(page.firstEmbedID(in: input)))
        page.tab.click(x: (box.left + box.right) / 2, y: (box.top + box.bottom) / 2)
    }

    private static func result(_ page: LayoutTestPage) -> String? {
        return page.frame.js.evaluate("state() + '|' + log.join()")
    }
}
