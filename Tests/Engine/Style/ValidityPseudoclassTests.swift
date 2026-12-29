import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.16.3
@Suite(.serialized)
@MainActor
struct ValidityPseudoclassTests {
    private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    private static let fields: String = """
        <form id=f><input id=a required><input id=b value=x required><textarea id=c required></textarea><select id=d></select><input id=e type=email value=x><input id=h type=hidden required><button id=g>x</button><button id=k type=button>x</button></form>
        <form id=f2><fieldset id=s><input id=i><p id=p>x</p></fieldset><fieldset id=s2><input id=j type=range required></fieldset></form><input id=o form=f2 required><input id=q disabled required>
        """

    // MARK: - Matching

    @Test(arguments: [
        (":invalid", "f,a,c,e,f2,o"), (":valid", "b,d,g,s,i,s2,j"), (":required", "a,b,c,o,q"), (":optional", "d,e,i"), ("input:not(:invalid):not(:valid)", "h,q"), ("form:has(#a:invalid)", "f"), ("form:invalid > button", "g,k"), ("fieldset:is(:valid, :invalid)", "s,s2"),
        (":INVALID:required", "a,c,o"), (":user-invalidd", ""),
    ])
    func fieldsMatch(selector: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: Self.fields, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        #expect(page.frame.js.evaluate("Array.from(document.querySelectorAll('\(selector)')).map(function (e) { return e.id; }).join()") == expected)
    }

    // MARK: - Later changes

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
        page.tab.keypress("x")
        #expect(Self.redOnes(page) == "")
        page.tab.deleteBackward()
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
