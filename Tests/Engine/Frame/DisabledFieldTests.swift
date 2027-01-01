import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.19.5
@Suite(.serialized)
@MainActor
struct DisabledFieldTests {
    private static let html: String = """
        <form id="f"><fieldset id="s" disabled><legend><input id="top" type="checkbox"></legend><legend><input id="second" type="checkbox"></legend><button id="inner">inner</button><fieldset><legend><input id="deep" type="checkbox"></legend></fieldset></fieldset>
        <input id="box" type="checkbox" disabled><input id="dot" type="radio" disabled><input id="text" value="kept" disabled><button id="go" disabled><b id="word">send</b></button><label for="box" id="l">name</label><input id="on" type="checkbox"><input id="free" value="old"></form>
        """
    private static let setup: String = """
        var log = [], e = {}; ['s', 'top', 'second', 'inner', 'deep', 'box', 'dot', 'text', 'go', 'word', 'l', 'on', 'free', 'f'].forEach(function (id) { e[id] = document.getElementById(id); });
        ['click', 'dblclick', 'change', 'submit'].forEach(function (type) { document.addEventListener(type, function (event) { log.push(type + ':' + event.target.id); if (type === 'submit') event.preventDefault(); }); });
        """

    // MARK: - Clicks

    @Test(arguments: ["box", "dot", "text", "second", "deep"])
    func aClickDoesNothing(id: String) throws {
        let page: LayoutTestPage = Self.page()
        try Self.click(id, page)
        #expect(Self.value("log.join() + '|' + e.\(id).checked + '|' + e.text.value", page) == "|false|kept")
        #expect(page.frame.focus == nil)
    }

    @Test(arguments: ["on", "top"])
    func aUsableFieldStillReacts(id: String) throws {
        let page: LayoutTestPage = Self.page()
        try Self.click(id, page)
        #expect(Self.value("log.join() + '|' + e.\(id).checked", page) == "click:\(id),change:\(id)|true")
    }

    @Test func aDisabledButtonDoesNotSend() {
        let page: LayoutTestPage = Self.page()
        let point: Point = page.textPoint("send", offset: 1)
        page.tab.click(x: point.x, y: point.y)
        #expect(Self.value("String(log.indexOf('submit:f'))", page) == "-1")
        #expect(page.frame.focus == nil)
    }

    @Test func aLabelDoesNotReachIt() {
        let page: LayoutTestPage = Self.page()
        let point: Point = page.textPoint("name", offset: 1)
        page.tab.click(x: point.x, y: point.y)
        #expect(Self.value("log.join() + '|' + e.box.checked", page) == "click:l|false")
    }

    @Test func aDoubleClickSendsNothing() throws {
        let page: LayoutTestPage = Self.page()
        let center: Point = try Self.center("box", page)
        page.tab.press(MouseInput(position: center, clickCount: 2))
        page.tab.release(MouseInput(position: center, clickCount: 2))
        #expect(Self.value("log.join()", page) == "")
    }

    // The click rules and :disabled must agree on every field.
    @Test(arguments: ["top", "second", "deep", "inner", "box", "dot", "text", "go", "on", "free"])
    func aScriptClickAgreesWithTheSelector(id: String) {
        #expect(Self.value("var wasDisabled = e.\(id).matches(':disabled'); e.\(id).click(); String(wasDisabled !== log.includes('click:\(id)'))", Self.page()) == "true")
    }

    @Test(arguments: [
        ("e.s.disabled = false; e.second.click(); e.second.checked", "true"), ("e.s.prepend(e.on); e.on.click(); e.on.checked", "false"), ("e.box.disabled = false; e.box.click(); e.box.checked", "true"), ("e.box.checked = true; e.box.checked", "true"),
        ("e.on.onclick = function () { e.on.disabled = true; }; e.on.click(); e.on.checked", "true"),
    ])
    func theStateCanChange(code: String, expected: String) {
        #expect(Self.value("String((0, eval)(`\(code)`))", Self.page()) == expected)
    }

    // MARK: - Focus and keys

    // HTML §6.6.2: a focusable area is not actually disabled.
    @Test func theTabKeySkipsIt() {
        let page: LayoutTestPage = Self.page()
        var order: [String] = []
        while order.count < 20, page.tab.content.advanceTab() { order.append(page.tab.focus?.attributes["id"] ?? "?") }
        #expect(order == ["top", "on", "free"])
    }

    @Test func aScriptCannotFocusIt() {
        let page: LayoutTestPage = Self.page()
        #expect(Self.value("e.text.focus(); e.inner.focus(); document.activeElement.tagName", page) == "BODY")
        #expect(Self.value("e.free.focus(); document.activeElement.id", page) == "free")
    }

    @Test func aFocusedFieldThatIsDisabledTakesNoKeys() {
        let page: LayoutTestPage = Self.page()
        _ = Self.value("e.free.focus(); ''", page)
        page.tab.type("a")
        _ = Self.value("e.free.disabled = true; ''", page)
        page.tab.type("b")
        #expect(Self.value("e.free.value", page) == "olda")
    }

    // HTML §4.10.22.2: a disabled default button stops the enter key from sending the form.
    @Test(arguments: [("", "0"), ("e.go.disabled = false;", "0"), ("e.s.disabled = false;", "1"), ("e.inner.type = 'button';", "0"), ("e.inner.type = 'button'; e.go.disabled = false;", "1"), ("e.inner.remove(); e.go.remove();", "1")])
    func theEnterKeyNeedsAUsableButton(code: String, expected: String) {
        let page: LayoutTestPage = Self.page()
        _ = Self.value("\(code) e.free.focus(); ''", page)
        page.tab.tap("Enter")
        #expect(Self.value("String(log.filter(function (x) { return x === 'submit:f'; }).length)", page) == expected)
    }

    // MARK: - Sent values

    // HTML §4.10.22.4
    @Test func aDisabledFieldsetSendsNothing() {
        let page: LayoutTestPage = LayoutTestPage(html: "<form id=\"f\"><fieldset disabled><legend><input name=\"a\" value=\"1\"></legend><input name=\"b\" value=\"2\"><select name=\"c\"><option>3</option></select></fieldset><input name=\"d\" value=\"4\"><input name=\"e\" value=\"5\" disabled></form>", rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        #expect(Self.value("Array.from(new FormData(document.getElementById('f'))).join('&')", page) == "a,1&d,4")
    }

    // MARK: - Helpers

    private static func page() -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "form, fieldset, legend { display: block }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setup", code: setup)
        return page
    }

    private static func value(_ code: String, _ page: LayoutTestPage) -> String? {
        return page.frame.js.evaluate(code)
    }

    private static func center(_ id: String, _ page: LayoutTestPage) throws -> Point {
        let field: ElementRef = try #require(page.firstElement(id: id))
        let box: Rect = page.tree.selfRect(try #require(page.firstEmbedID(in: field)))
        return Point(x: (box.left + box.right) / 2, y: (box.top + box.bottom) / 2)
    }

    private static func click(_ id: String, _ page: LayoutTestPage) throws {
        let center: Point = try center(id, page)
        page.tab.click(x: center.x, y: center.y)
    }
}
