import Testing

@testable import Engine
@testable import TestSupport

// DOM §4.2.6
@Suite(.serialized)
@MainActor
struct SelectorQueryTests {
    // Selectors 4 §14.2
    @Test(arguments: [
        ("[document.body.matches('html > body'), document.getElementById('two').matches('.menu > li')].join()", "true,false"), ("document.getElementById('a2').closest('ul > li').id", "two"),
        ("document.getElementById('a2').closest('.menu > li').id", "one"), ("ids(document.getElementById('one').querySelectorAll('.menu > li > a'))", "a1"), ("ids(document.querySelectorAll('.menu > > li'))", ""),
        ("var o = new DOMParser().parseFromString('<div><p>x</p></div><p>y</p>', 'text/html'); [o.querySelectorAll('body > p').length, o.querySelectorAll('* > html').length].join()", "1,0"),
    ])
    func childrenAreFound(code: String, expected: String) {
        let html: String = "<html><body><ul id=\"u\" class=\"menu\"><li id=\"one\"><a id=\"a1\">x</a><ul id=\"sub\"><li id=\"two\"><a id=\"a2\">y</a></li></ul></li></ul></body></html>"
        #expect(Self.value(code, html: html) == expected)
    }

    // Selectors 4 §4.5
    @Test(arguments: [
        ("document.querySelectorAll('div:has(p)').length", "2"), ("document.querySelector('div:has(> p)').id", "in"), ("document.querySelectorAll('p:has(+ i)').length", "1"), ("out.matches(':has(i)')", "true"), ("p.closest('div:not(:has(> p))').id", "out"),
        ("out.querySelectorAll('div:has(p)').length", "1"), ("out.remove(); out.querySelectorAll('div:has(p)').length", "1"), ("var f = document.createDocumentFragment(); f.append(out); f.querySelectorAll('div:has(p)').length", "2"),
        ("var r = p.parentNode.attachShadow({ mode: 'open' }); r.innerHTML = '<u><b></b></u>'; r.querySelectorAll('u:has(b)').length", "1"),
        ("new DOMParser().parseFromString('<u><b></b></u>', 'text/html').querySelectorAll('u:has(b)').length", "1"),
    ])
    func whatAnElementHoldsIsFound(code: String, expected: String) {
        #expect(Self.value("var out = document.getElementById('out'), p = document.getElementById('p'); \(code)", html: "<div id=\"out\"><div id=\"in\"><p id=\"p\">x</p><i>y</i></div></div>") == expected)
    }

    // Selectors 4 §8.4
    @Test(arguments: [
        ("ids(box.querySelectorAll(':scope > p'))", "a,c"), ("ids(box.querySelectorAll('div > p'))", "a,b,c"), ("ids(box.querySelectorAll(':scope p'))", "a,b,c"), ("ids(box.querySelectorAll(':scope > div > p'))", "b"),
        ("ids(box.querySelectorAll(':SCOPE > p + div'))", "in"), ("ids(box.querySelectorAll(':scope'))", ""), ("ids(box.querySelectorAll('div:scope > p'))", "a,c"), ("ids(box.querySelectorAll('p:scope > p'))", ""),
        ("ids(box.querySelectorAll(':not(:scope) > p'))", "b"), ("ids(box.querySelectorAll(':is(:scope, em) > p'))", "a,c"), ("ids(box.querySelectorAll(':scope ~ p'))", ""), ("ids(box.querySelectorAll('body > :scope > p'))", "a,c"),
        ("box.querySelector(':scope > div').id", "in"), ("box.matches(':scope')", "true"), ("box.matches('body > :scope')", "true"), ("box.matches(':scope > div')", "false"), ("b.closest(':scope').id", "b"),
        ("String(b.closest(':scope > div'))", "null"), ("document.querySelector(':scope').tagName", "HTML"), ("ids(document.querySelectorAll(':scope > body > div'))", "box"),
        ("var f = document.createDocumentFragment(); f.append(box); ids(f.querySelectorAll(':scope > div'))", "box"), ("var e = box.cloneNode(true); ids(e.querySelectorAll(':scope > p'))", "a,c"),
        ("var r = box.attachShadow({ mode: 'open' }); r.innerHTML = '<u id=\"u\"><u id=\"v\"></u></u>'; ids(r.querySelectorAll(':scope > u'))", "u"),
        ("var o = new DOMParser().parseFromString('<p id=\"p\">x</p>', 'text/html'); ids(o.querySelectorAll(':scope > body > p')) + '|' + o.querySelector(':scope').tagName", "p|HTML"),
    ])
    func scopeIsTheElementTheSearchStartsFrom(code: String, expected: String) {
        let html: String = "<html><body><div id=\"box\"><p id=\"a\">1</p><div id=\"in\"><p id=\"b\">2</p></div><p id=\"c\">3</p></div></body></html>"
        #expect(Self.value("var box = document.getElementById('box'), b = document.getElementById('b'); \(code)", html: html) == expected)
    }

    // HTML §4.16.3
    @Test func fieldsAreFoundByTheirState() {
        #expect(Self.value("ids(document.querySelectorAll(':invalid, :checked'))", html: "<input id=a required><input id=b><input id=c type=checkbox checked>") == "a,c")
    }

    // MARK: - Helpers

    private static func value(_ code: String, html: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        return withExtendedLifetime(page, {
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.run(script: "setup", code: "function ids(list) { return Array.from(list).map(function (e) { return e.id; }).join(); }")
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
