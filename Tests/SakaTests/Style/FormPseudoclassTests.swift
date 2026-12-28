import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.16.3
@Suite(.serialized)
@MainActor
struct FormPseudoclassTests {
    nonisolated private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    private static let fields: String = """
        <div id="w"><input id="on" type="CHECKBOX" checked><input id="off" type="checkbox"><input id="r1" type="radio" checked><input id="r2" type="radio"><input id="t" type="text" checked><p id="p" checked>x</p></div>
        <select id="s"><option id="o1">1</option><option id="o2" selected>2</option></select>
        <select id="u"><option id="u1" disabled>1</option><optgroup><option id="u2">2</option></optgroup><option id="u3">3</option></select>
        <select id="m" multiple><option id="m1">1</option><option id="m2" selected>2</option><option id="m3" selected>3</option></select>
        <select id="z" size="3"><option id="z1">1</option></select>
        """
    private static let disabled: String = """
        <fieldset id="f" disabled><legend><input id="i1"></legend><legend><input id="i2"></legend><div><button id="b1">x</button></div><fieldset id="f2"><legend><input id="i3"></legend></fieldset></fieldset>
        <select id="s" disabled><option id="o1">1</option></select><select id="s2"><optgroup id="g" disabled><option id="o2">2</option></optgroup><option id="o3" disabled>3</option></select>
        <textarea id="t" disabled></textarea><button id="b2" disabled="false">x</button><button id="b3">x</button><a id="a" disabled>x</a><p id="p" disabled>x</p>
        """

    // MARK: - Matching

    @Test(arguments: [
        (":checked", "on,r1,o2,u2,m2,m3"), ("input:checked", "on,r1"), (":CHECKED", "on,r1,o2,u2,m2,m3"), ("input:not(:checked)", "off,r2,t"), ("#s option:checked", "o2"), ("div:has(> :checked)", "w"), (":checked + input", "off,r2"),
        ("option:checked:disabled", ""), (":checkedd", ""),
    ])
    func checkedFieldsMatch(selector: String, expected: String) {
        #expect(Self.value(Self.found(selector), html: Self.fields) == expected)
    }

    @Test(arguments: [
        (":disabled", "f,i2,b1,f2,i3,s,g,o2,o3,t,b2"), (":enabled", "i1,o1,s2,b3"), ("button:not(:disabled)", "b3"), ("a:disabled, a:enabled, p:disabled, p:enabled", ""), ("select:disabled > option", "o1"),
    ])
    func disabledFieldsMatch(selector: String, expected: String) {
        #expect(Self.value(Self.found(selector), html: Self.disabled) == expected)
    }

    // Selectors 4 §15: a pseudo-class counts like a class.
    @Test(arguments: [
        ("input:checked { color: red } input { color: blue }", true), ("input:enabled { color: red } input { color: blue }", true), ("input:checked { color: blue } #on { color: red }", true), ("input:checked { color: red } input.k { color: blue }", false),
        ("html:root input { color: red } html input { color: blue }", true),
    ])
    func aPseudoclassCounts(rules: String, isRed: Bool) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<input id=\"on\" class=\"k\" type=\"checkbox\" checked>", rules: rules)
        #expect((try #require(page.firstElement(id: "on")).style.computed.text.color == Self.red) == isRed)
    }

    // MARK: - Checked state

    // HTML §4.10.5: the checked attribute decides until the user or a script changes the state.
    @Test(arguments: [
        ("off.setAttribute('checked', '')", "true"), ("off.setAttribute('checked', ''); off.removeAttribute('checked')", "false"), ("off.checked = false; off.setAttribute('checked', '')", "false"), ("off.checked = true; off.removeAttribute('checked')", "true"),
        ("off.click(); off.click(); off.setAttribute('checked', '')", "false"), ("var w = document.getElementById('w'); w.innerHTML = '<input type=\"checkbox\" checked>'; off = w.firstChild", "true"),
        ("off = document.createElement('input'); off.setAttribute('checked', ''); off.type = 'radio'", "true"), ("off.setAttribute('checked', ''); off = off.cloneNode(); off.removeAttribute('checked')", "false"), ("off.checked = true; off = off.cloneNode()", "true"),
    ])
    func theAttributeDecidesUntilTheStateChanges(code: String, expected: String) {
        #expect(Self.value("var off = document.getElementById('off'); \(code); off.checked + ',' + off.matches(':checked')", html: Self.fields) == "\(expected),\(expected)")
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
        #expect(Self.value("var [a, b, c, d, e, f] = ['a', 'b', 'c', 'd', 'e', 'f'].map(function (id) { return document.getElementById(id); }); \(code); \(Self.found(":checked"))", html: html) == expected)
    }

    // HTML §2.6.1: disabled reflects the attribute as a boolean.
    @Test(arguments: ["button", "fieldset", "input", "optgroup", "option", "select", "textarea"])
    func disabledIsAProperty(tag: String) {
        #expect(Self.value("var e = document.createElement('\(tag)'), log = [e.disabled]; e.disabled = 'yes'; log.push(e.disabled, e.getAttribute('disabled') === '', e.matches(':disabled')); e.disabled = 0; log.push(e.disabled, e.hasAttribute('disabled')); log.join()", html: "") == "false,true,true,true,false,false")
        #expect(Self.value("'disabled' in document.createElement('p')", html: "") == "false")
    }

    @Test(arguments: [
        ("document.querySelectorAll('div:has(p)').length", "2"), ("document.querySelector('div:has(> p)').id", "in"), ("document.querySelectorAll('p:has(+ i)').length", "1"), ("out.matches(':has(i)')", "true"), ("p.closest('div:not(:has(> p))').id", "out"),
        ("out.querySelectorAll('div:has(p)').length", "1"), ("out.remove(); out.querySelectorAll('div:has(p)').length", "1"), ("var f = document.createDocumentFragment(); f.append(out); f.querySelectorAll('div:has(p)').length", "2"),
        ("var r = p.parentNode.attachShadow({ mode: 'open' }); r.innerHTML = '<u><b></b></u>'; r.querySelectorAll('u:has(b)').length", "1"),
        ("new DOMParser().parseFromString('<u><b></b></u>', 'text/html').querySelectorAll('u:has(b)').length", "1"),
    ])
    func scriptsCanAskWhatAnElementHolds(code: String, expected: String) {
        #expect(Self.value("var out = document.getElementById('out'), p = document.getElementById('p'); \(code)", html: "<div id=\"out\"><div id=\"in\"><p id=\"p\">x</p><i>y</i></div></div>") == expected)
    }

    // MARK: - Later changes

    @Test(arguments: [
        ("c.click()", "c,n,x"), ("c.checked = true", "c,n,x"), ("c.setAttribute('checked', '')", "c,n,x"), ("c.click(); c.click()", ""), ("c.onclick = function (e) { e.preventDefault(); }; c.click()", ""), ("c.checked = true; c.type = 'text'", ""),
        ("b.disabled = true", "b,y"), ("b.setAttribute('disabled', '')", "b,y"), ("g.setAttribute('disabled', '')", "g,b,y"), ("g.setAttribute('disabled', ''); g.removeAttribute('disabled')", ""),
    ])
    func aChangeIsNoticed(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<input id=\"c\" type=\"checkbox\"><p id=\"n\">1</p><div id=\"d\"><i id=\"x\">2</i></div><fieldset id=\"g\"><button id=\"b\">3</button><i id=\"y\">4</i></fieldset>",
            rules: ":checked, :checked + p, :checked ~ div i, :disabled, :disabled + i { background-color: red }"
        )
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: "var [c, b, g] = ['c', 'b', 'g'].map(function (id) { return document.getElementById(id); }); \(code)")
        page.frame.render()
        let styled: [String] = ["c", "n", "d", "x", "g", "b", "y"].filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == Self.red })
        #expect(styled.joined(separator: ",") == expected)
    }

    // MARK: - Helpers

    private static func found(_ selector: String) -> String {
        return "Array.from(document.querySelectorAll('\(selector)')).map(function (e) { return e.id || e.tagName; }).join()"
    }

    private static func value(_ code: String, html: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        return withExtendedLifetime(page, {
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
