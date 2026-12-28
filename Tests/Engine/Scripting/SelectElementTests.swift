import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.7 and §4.10.10
@Suite(.serialized)
@MainActor
struct SelectElementTests {
    private static let html: String = """
        <form id="f"><select id="s" name="s"><option id="a" value="1">one</option><optgroup label="g"><option id="b" label="B" selected> two  words </option></optgroup><option id="c" disabled>three</option></select>
        <select id="m" name="m" multiple><option value="x" selected>X</option><option value="y">Y</option><option value="z" selected>Z</option></select><select id="e" name="e"></select><select id="u"><option disabled>1</option><option id="u2">2</option></select>
        <select id="big" size="3"><option>1</option></select></form><option id="lone">l</option>
        """

    // MARK: - Reading

    @Test(arguments: [
        ("[s.options.length, s.options instanceof HTMLOptionsCollection, s.options instanceof HTMLCollection, s.options === s.options, s.options[1].id, s.options.namedItem('c').id, s.options.a.id, s.length, s.item(0).id, s.namedItem('b').id]", "3,true,true,true,b,c,a,3,a,b"),
        ("[s.selectedIndex, s.value, s.options.selectedIndex, s.selectedOptions.length, s.selectedOptions[0].id, s.type]", "1,two words,1,1,b,select-one"),
        ("[m.selectedIndex, m.value, m.selectedOptions.length, m.type, m.multiple, m.size, big.size]", "0,x,2,select-multiple,true,0,3"),
        ("[e.selectedIndex, e.value === '', u.selectedIndex, u.value, big.selectedIndex]", "-1,true,1,2,-1"),
        ("[a.text, b.text, a.value, b.value, a.label, b.label, a.index, b.index, c.index, lone.index]", "one,two words,1,two words,one,B,0,1,2,0"),
        ("[a.selected, b.selected, a.defaultSelected, b.defaultSelected, a.form.id, lone.form]", "false,true,false,true,f,"),
        ("[Array.from(s.options, function (o) { return o.id; }).join('+'), Object.prototype.toString.call(s.options)]", "a+b+c,[object HTMLOptionsCollection]"),
        ("var name; try { new HTMLOptionsCollection(); } catch (error) { name = error.name; } name", "TypeError"),
    ])
    func optionsAreRead(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // MARK: - Choosing

    @Test(arguments: [
        ("s.selectedIndex = 0", "0,1,1"), ("s.value = 'two words'", "1,two words,1"), ("s.value = 'none'", "-1,,0"), ("s.selectedIndex = -1", "-1,,0"), ("s.selectedIndex = 99", "-1,,0"), ("s.selectedIndex = 2", "2,three,1"),
        ("a.selected = true", "0,1,1"), ("b.selected = false", "0,1,1"), ("s.selectedIndex = -1; a.selected = true", "0,1,1"), ("s.selectedIndex = -1; a.selected = false", "0,1,1"), ("a.setAttribute('selected', '')", "1,two words,1"),
        ("b.removeAttribute('selected')", "0,1,1"), ("a.selected = true; b.setAttribute('selected', '')", "0,1,1"), ("s.options.selectedIndex = 0", "0,1,1"), ("s.selectedIndex = -1; s.multiple = true; a.selected = b.selected = true", "0,1,2"),
        ("s.selectedIndex = -1; s.innerHTML = '<option>n</option>'", "0,n,1"), ("s.selectedIndex = -1; s.add(new Option('n'))", "0,1,1"), ("s.selectedIndex = -1; s.lastElementChild.previousElementSibling.append(new Option('n'))", "0,1,1"),
    ])
    func oneOptionIsChosen(code: String, expected: String) {
        #expect(Self.value(of: "\(code); [s.selectedIndex, s.value, s.selectedOptions.length]") == expected)
        #expect(Self.value(of: "\(code); [s.querySelectorAll(':checked').length === s.selectedOptions.length]") == "true")
    }

    @Test(arguments: [
        ("m.options[1].selected = true; m.selectedOptions.length", "3"), ("m.options[0].selected = false; [m.selectedOptions.length, m.selectedIndex]", "1,2"), ("m.value = 'y'; [m.selectedOptions.length, m.selectedIndex]", "1,1"),
        ("var k = m.cloneNode(true); k.options[0].selected = false; [m.selectedOptions.length, k.selectedOptions.length]", "2,1"),
        ("s.selectedIndex = 0; s.cloneNode(true).selectedIndex", "1"),
    ])
    func manyOptionsCanBeChosen(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    @Test(arguments: [
        ("", "s=two words,m=x,m=z"), ("s.selectedIndex = 0; m.options[1].selected = true", "s=1,m=x,m=y,m=z"), ("s.selectedIndex = -1; m.selectedIndex = -1", ""), ("s.selectedIndex = 2", "m=x,m=z"), ("e.innerHTML = '<option>q</option>'", "s=two words,m=x,m=z,e=q"),
    ])
    func theChosenOptionsAreSent(code: String, expected: String) {
        #expect(Self.value(of: "\(code); Array.from(new FormData(f), function (entry) { return entry.join('='); })") == expected)
    }

    // MARK: - Changing the list

    @Test(arguments: [
        ("s.add(new Option('n', 'v'))", "a,b,c,v"), ("s.add(new Option('n', 'v'), 0)", "v,a,b,c"), ("s.add(new Option('n', 'v'), b)", "a,v,b,c"), ("s.add(new Option('n', 'v'), 99)", "a,b,c,v"), ("s.options.add(new Option('n', 'v'), null)", "a,b,c,v"),
        ("s.remove(1)", "a,c"), ("s.remove(-1); s.remove(9)", "a,b,c"), ("s.options.remove(0)", "b,c"), ("s.options.length = 1", "a"), ("s.length = 0", ""), ("s.options.length = 4; s.options[3].value = 'q'", "a,b,c,q"),
        ("s.options[0] = new Option('n', 'v')", "v,b,c"), ("s.options[4] = new Option('n', 'v'); s.options[3].value = 'q'", "a,b,c,q,v"), ("s.options[1] = null", "a,c"),
    ])
    func theListChanges(code: String, expected: String) {
        #expect(Self.value(of: "\(code); Array.from(s.options, function (o) { return o.id || o.value; })") == expected)
    }

    @Test(arguments: [
        ("var o = new Option('t', 'v', true, false); [o.text, o.value, o.defaultSelected, o.selected, o instanceof HTMLOptionElement, new Option().value === '', new Option('t').value]", "t,v,true,false,true,true,t"),
        ("s.remove(); String(document.getElementById('s'))", "null"), ("var name; try { s.add(f); } catch (error) { name = error.name; } name", "TypeError"), ("var name; try { s.options[0] = f; } catch (error) { name = error.name; } name", "TypeError"),
        ("var name; try { s.add(new Option(), lone); } catch (error) { name = error.name; } name", "NotFoundError"), ("a.text = 'new'; [a.textContent, a.text]", "new,new"), ("b.label = 'L'; [b.getAttribute('label'), b.label]", "L,L"),
        ("a.value = '9'; [a.getAttribute('value'), s.options[0].value]", "9,9"), ("s.multiple = false; m.multiple = false; [m.hasAttribute('multiple'), m.selectedIndex]", "false,2"),
    ])
    func optionsAreMadeAndChanged(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    @Test func aNewChoiceIsStyled() {
        let page: LayoutTestPage = Self.page(rules: "option { display: block; width: 5px } option:checked { width: 9px }")
        let width: String = "getComputedStyle(document.getElementById('a')).width"
        #expect(page.frame.js.evaluate(width) == "5px")
        page.frame.js.run(script: "test", code: "document.getElementById('s').selectedIndex = 0")
        #expect(page.frame.js.evaluate(width) == "9px")
    }

    // MARK: - Helpers

    private static func page(rules: String = "") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: rules)
        page.frame.setURL(WebURL("https://a.example/"))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = page()
        return withExtendedLifetime(page, {
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("['f', 's', 'a', 'b', 'c', 'm', 'e', 'u', 'big', 'lone'].forEach(function (id) { window[id] = document.getElementById(id); }); String((0, eval)(__code))")
        })
    }
}
