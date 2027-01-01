import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.16.3
@Suite(.serialized)
@MainActor
struct ValidityRestyleTests {
    private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)

    @Test(arguments: [
        ("", "f,a,n"), ("a.value = 'x'", ""), ("a.value = 'x'; a.value = ''", "f,a,n"), ("a.required = false", ""), ("a.disabled = true", ""), ("a.remove()", ""), ("b.setCustomValidity('no')", "f,a,n,b"), ("a.value = 'x'; b.setCustomValidity('no'); b.setCustomValidity('')", ""),
        ("r1.required = true", "f,a,n,r1,r2"), ("r1.required = true; r2.checked = true", "f,a,n"), ("a.value = 'x'; f.append(document.createElement('input')); f.lastChild.required = true", "f,n"), ("a.setAttribute('type', 'hidden')", ""),
    ])
    func aChangeIsNoticed(code: String, expected: String) {
        let page: LayoutTestPage = Self.page(":invalid, form:invalid #n { background-color: red }")
        page.frame.js.run(script: "test", code: code)
        #expect(Self.redOnes(page) == expected)
    }

    @Test func aChangeBetweenTwoFramesIsNoticed() {
        let page: LayoutTestPage = Self.page("form:has(:invalid) #n, #a:invalid + p, #b:required { background-color: red }")
        #expect(Self.redOnes(page) == "m,n")
        for (code, expected): (String, String) in [("a.value = 'x'", ""), ("a.value = ''", "m,n"), ("a.matches(':valid'); a.value = 'x'; a.matches(':valid')", ""), ("b.required = true", "n,b")] {
            page.frame.js.run(script: "test", code: code)
            #expect(Self.redOnes(page) == expected)
        }
    }

    @Test func typingIsNoticed() {
        let page: LayoutTestPage = Self.page("#a:invalid { background-color: red }")
        page.frame.focusElement(page.firstElement(id: "a"))
        #expect(Self.redOnes(page) == "a")
        page.tab.type("x")
        #expect(Self.redOnes(page) == "")
        page.tab.tap("Backspace")
        #expect(Self.redOnes(page) == "a")
    }

    // MARK: - Helpers

    private static func page(_ rules: String) -> LayoutTestPage {
        let html: String = "<form id=f><input id=a required><p id=m>x</p><p id=n>x</p><input id=b><input id=r1 type=radio name=r><input id=r2 type=radio name=r></form>"
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "['f', 'a', 'b', 'r1', 'r2'].forEach(function (id) { window[id] = document.getElementById(id); });")
        return page
    }

    private static func redOnes(_ page: LayoutTestPage) -> String {
        page.frame.render()
        return ["f", "a", "m", "n", "b", "r1", "r2"].filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == red }).joined(separator: ",")
    }
}
