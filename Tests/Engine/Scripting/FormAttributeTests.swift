import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.18.3
@Suite(.serialized)
@MainActor
struct FormAttributeTests {
    private static let page: String = """
        <input id=before name=before value=1 form=f><form id=f><input id=own name=own value=2><input id=gone name=gone value=3 form=g></form><form id=g></form>\
        <button id=go form=f name=how value=b>go</button><input id=lost name=lost form=nothing><form id=h><input id=wrong name=wrong form=own></form>
        """

    @Test(arguments: [
        ("before.form === f", "true"), ("go.form === f", "true"), ("gone.form === g", "true"), ("lost.form === null", "true"), ("wrong.form === null", "true"),
        ("Array.from(f.elements, function (e) { return e.name; }).join()", "before,own,how"), ("new URLSearchParams(new FormData(f)).toString()", "before=1&own=2"),
        ("new URLSearchParams(new FormData(f, go)).toString()", "before=1&own=2&how=b"), ("new URLSearchParams(new FormData(g)).toString()", "gone=3"),
        ("before.setAttribute('form', 'g'); [before.form === g, f.elements.length, g.elements.length].join()", "true,2,2"),
        ("gone.removeAttribute('form'); gone.form === f", "true"), ("f.id = 'x'; [before.form === null, f.elements.length].join()", "true,1"),
        ("before.remove(); before.form === null", "true"),
    ])
    func aFieldCanNameItsForm(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.page, rules: "")
        return withExtendedLifetime(page, { () -> String? in
            let js: JSRuntime = JSRuntime(frame: page.frame)
            page.frame.setJSRuntime(js)
            js.engine.setGlobal("__code", .string(code))
            return js.evaluate("(function () { try { Array.from(document.querySelectorAll('[id]')).forEach(function (e) { window[e.id] = e; }); return String((0, eval)(__code)); } catch (error) { return String(error); } })()")
        })
    }
}
