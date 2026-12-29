import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.18.3 and §13.2.6.4.9
@Suite(.serialized)
@MainActor
struct TableFormTests {
    private static let page: String = """
        <div id=top><table id=t><form id=f><tr><td><input id=a name=a value=1></td><td><select name=s><option>x</select></td></tr><tr><td><button id=go name=how value=b>go</button></td></tr></form></table>\
        <input id=late name=late value=2></div><form id=g><input id=c name=c value=3></form><input id=out name=out value=4>
        """

    @Test(arguments: [
        ("f.children.length", "0"), ("a.form === f", "true"), ("go.form === f", "true"), ("c.form === g", "true"), ("out.form === null", "true"),
        ("Array.from(f.elements, function (e) { return e.name; }).join()", "a,s,how"), ("new URLSearchParams(new FormData(f)).toString()", "a=1&s=x"),
        ("new URLSearchParams(new FormData(f, go)).toString()", "a=1&s=x&how=b"), ("new URLSearchParams(new FormData(g)).toString()", "c=3"),
    ])
    func fieldsInATableKnowTheirForm(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test(arguments: [
        ("a.remove(); [a.form === null, f.elements.length].join()", "true,2"), ("top_.remove(); a.form === f", "true"), ("f.remove(); a.form === null", "true"),
        ("g.append(a); [a.form === g, f.elements.length].join()", "true,2"),
        ("var d = document.createElement('div'); d.innerHTML = '<table><form><tr><td><input></table>'; d.querySelector('input').form === d.querySelector('form')", "true"),
        ("var d = new DOMParser().parseFromString('<table><form><tr><td><input></table>', 'text/html'); d.querySelector('input').form === d.querySelector('form')", "true"),
        ("var b = t.querySelector('tbody'); b.innerHTML = '<tr><td>1<td>2'; [b.rows, b.children.length, b.firstChild.children.length].slice(1).join()", "1,2"),
        ("t.innerHTML = '<tr><td>1'; t.firstChild.tagName", "TBODY"),
    ])
    func theFormIsForgottenWhenTheyArePutApart(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.page, rules: "")
        return withExtendedLifetime(page, { () -> String? in
            let js: JSRuntime = JSRuntime(frame: page.frame)
            page.frame.setJSRuntime(js)
            js.engine.setGlobal("__code", .string(code))
            return js.evaluate("(function () { try { ['f', 'g', 'a', 'c', 'go', 'out', 't'].forEach(function (id) { window[id] = document.getElementById(id); }); window.top_ = document.getElementById('top'); return String((0, eval)(__code)); } catch (error) { return String(error); } })()")
        })
    }
}
