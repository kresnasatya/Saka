import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §6.6.4
@Suite(.serialized)
@MainActor
struct InputClickTests {
    @Test(arguments: ["text", "email", "number", "password", "button", "reset", "range"])
    func aClickKeepsTheValue(type: String) throws {
        let page: LayoutTestPage = try Self.clicked("<input id=t type=\(type) value=12>")
        #expect(page.frame.js.evaluate("[document.activeElement === t, t.value, t.getAttribute('value')].join()") == "true,12,12")
    }

    @Test func typingGoesOnAtTheEnd() throws {
        let page: LayoutTestPage = try Self.clicked("<input id=t value=ab>")
        page.tab.keypress("c")
        #expect(page.frame.js.evaluate("t.value") == "abc")
        page.tab.deleteBackward()
        page.tab.deleteBackward()
        #expect(page.frame.js.evaluate("t.value") == "a")
    }

    @Test func aClickIsNoChangeByTheUser() throws {
        let page: LayoutTestPage = try Self.clicked("<input id=t minlength=5 value=ab>")
        #expect(page.frame.js.evaluate("String(t.validity.tooShort)") == "false")
    }

    private static func clicked(_ html: String) throws -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "var t = document.getElementById('t'), box = t.getBoundingClientRect();")
        let x: Double = try #require(page.frame.js.evaluate("String(box.left + box.width / 2)").flatMap(Double.init(_:) as (String) -> Double?))
        let y: Double = try #require(page.frame.js.evaluate("String(box.top + box.height / 2)").flatMap(Double.init(_:) as (String) -> Double?))
        page.tab.click(x: CGFloat(x), y: CGFloat(y))
        return page
    }
}
