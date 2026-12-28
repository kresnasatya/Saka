import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ClassNameTests {
    @Test(arguments: [
        ("p.className", "a  b"), ("document.createElement('p').className", ""), ("p.className = 'x y'; p.getAttribute('class') + p.classList.contains('y')", "x ytrue"),
        ("p.className += ' c'; p.className", "a  b c"), ("p.setAttribute('class', 'z'); p.className", "z"), ("p.removeAttribute('class'); p.className", ""),
        ("p.className = ''; p.hasAttribute('class') + p.className", "true"), ("p.className = null; p.className", "null"), ("p.className = 5; typeof p.className + p.className", "string5"),
        ("p.className = 'q'; document.querySelector('.q') === p && document.querySelector('.a') === null", "true"), ("'className' in Element.prototype && !('className' in Text.prototype)", "true"),
    ])
    func itFollowsTheClassAttribute(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=p class='a  b'>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "setUp", code: "var p = document.getElementById('p');")
        #expect(js.evaluate("String((function () { return eval(\(quoted(code))); })())") == expected)
    }

    @Test func aNewClassChangesTheStyle() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=p>x</p>", rules: "p { width: 50px; } .wide { width: 90px; }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: "document.getElementById('p').className = 'wide'")
        page.frame.render()
        #expect(try #require(page.firstElement(tag: "p")).style.computed.box.size.width == .px(90))
    }

    private func quoted(_ code: String) -> String {
        return "\"" + code + "\""
    }
}
