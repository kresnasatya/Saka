import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CheckedStateTests {
    // HTML §4.10.5: the checked attribute decides until the user or a script changes the state.
    @Test(arguments: [
        ("off.setAttribute('checked', '')", "true"), ("off.setAttribute('checked', ''); off.removeAttribute('checked')", "false"), ("off.checked = false; off.setAttribute('checked', '')", "false"), ("off.checked = true; off.removeAttribute('checked')", "true"),
        ("off.click(); off.click(); off.setAttribute('checked', '')", "false"), ("var w = document.getElementById('w'); w.innerHTML = '<input type=\"checkbox\" checked>'; off = w.firstChild", "true"),
        ("off = document.createElement('input'); off.setAttribute('checked', ''); off.type = 'radio'", "true"), ("off.setAttribute('checked', ''); off = off.cloneNode(); off.removeAttribute('checked')", "false"), ("off.checked = true; off = off.cloneNode()", "true"),
    ])
    func theAttributeDecidesUntilTheStateChanges(code: String, expected: String) {
        #expect(Self.value("var off = document.getElementById('off'); \(code); off.checked + ',' + off.matches(':checked')", html: "<div id=\"w\"><input id=\"off\" type=\"checkbox\"></div>") == "\(expected),\(expected)")
    }

    // HTML §4.10.5.1.16 "radio button group"
    @Test(arguments: [
        ("a.checked = true", "a,d,e,g"), ("d.checked = true", "b,d,e,g"), ("c.checked = true", "b,c,d,e,g"), ("e.checked = false", "b,d,g"), ("f.checked = true", "b,d,e,f,g"), ("a.checked = true; b.checked = true", "b,d,e,g"),
    ])
    func oneRadioOfAGroupIsChecked(code: String, expected: String) {
        let html: String = """
            <form><input id="a" type="radio" name="n"><input id="b" type="radio" name="n" checked></form><form><input id="c" type="radio" name="m"><input id="d" type="radio" name="n" checked></form>
            <input id="e" type="radio" checked><input id="f" type="radio"><input id="g" type="checkbox" name="n" checked>
            """
        let found: String = "Array.from(document.querySelectorAll(':checked')).map(function (e) { return e.id; }).join()"
        #expect(Self.value("var [a, b, c, d, e, f] = ['a', 'b', 'c', 'd', 'e', 'f'].map(function (id) { return document.getElementById(id); }); \(code); \(found)", html: html) == expected)
    }

    // HTML §2.6.1: disabled reflects the attribute as a boolean.
    @Test(arguments: ["button", "fieldset", "input", "optgroup", "option", "select", "textarea"])
    func disabledIsAProperty(tag: String) {
        #expect(Self.value("var e = document.createElement('\(tag)'), log = [e.disabled]; e.disabled = 'yes'; log.push(e.disabled, e.getAttribute('disabled') === '', e.matches(':disabled')); e.disabled = 0; log.push(e.disabled, e.hasAttribute('disabled')); log.join()", html: "") == "false,true,true,true,false,false")
        #expect(Self.value("'disabled' in document.createElement('p')", html: "") == "false")
    }

    @Test(arguments: [
        ("c.click()", "c,n,x"), ("c.checked = true", "c,n,x"), ("c.click(); c.click()", ""), ("c.onclick = function (e) { e.preventDefault(); }; c.click()", ""), ("c.checked = true; c.type = 'text'", ""), ("b.disabled = true", "b,y"),
    ])
    func aChangeIsShown(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<input id=\"c\" type=\"checkbox\"><p id=\"n\">1</p><div id=\"d\"><i id=\"x\">2</i></div><fieldset id=\"g\"><button id=\"b\">3</button><i id=\"y\">4</i></fieldset>",
            rules: ":checked, :checked + p, :checked ~ div i, :disabled, :disabled + i { background-color: red }"
        )
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: "var [c, b] = ['c', 'b'].map(function (id) { return document.getElementById(id); }); \(code)")
        page.frame.render()
        let styled: [String] = ["c", "n", "d", "x", "g", "b", "y"].filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == BrowserColor(red: 1, green: 0, blue: 0) })
        #expect(styled.joined(separator: ",") == expected)
    }

    // MARK: - Helpers

    private static func value(_ code: String, html: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        return withExtendedLifetime(page, {
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
