import Testing

@testable import Engine
@testable import TestSupport

// Selectors 4 §8.4
@Suite(.serialized)
@MainActor
struct ScopeSelectorTests {
    @Test(arguments: [
        ("ids(box.querySelectorAll(':scope > p'))", "a,c"), ("ids(box.querySelectorAll('div > p'))", "a,b,c"), ("ids(box.querySelectorAll(':scope p'))", "a,b,c"), ("ids(box.querySelectorAll(':scope > div > p'))", "b"),
        ("ids(box.querySelectorAll(':SCOPE > p + div'))", "in"), ("ids(box.querySelectorAll(':scope'))", ""), ("ids(box.querySelectorAll('div:scope > p'))", "a,c"), ("ids(box.querySelectorAll('p:scope > p'))", ""),
        ("ids(box.querySelectorAll(':not(:scope) > p'))", "b"), ("ids(box.querySelectorAll(':is(:scope, em) > p'))", "a,c"), ("ids(box.querySelectorAll(':scope ~ p'))", ""), ("ids(box.querySelectorAll('body > :scope > p'))", "a,c"),
        ("box.querySelector(':scope > div').id", "in"), ("box.matches(':scope')", "true"), ("box.matches('body > :scope')", "true"), ("box.matches(':scope > div')", "false"), ("b.closest(':scope').id", "b"),
        ("String(b.closest(':scope > div'))", "null"), ("document.querySelector(':scope').tagName", "HTML"), ("ids(document.querySelectorAll(':scope > body > div'))", "box"),
    ])
    func itIsTheElementTheSearchStartsFrom(code: String, expected: String) {
        #expect(Self.value(code) == expected)
    }

    @Test(arguments: [
        ("var f = document.createDocumentFragment(); f.append(box); ids(f.querySelectorAll(':scope > div'))", "box"), ("var e = box.cloneNode(true); ids(e.querySelectorAll(':scope > p'))", "a,c"),
        ("var r = box.attachShadow({ mode: 'open' }); r.innerHTML = '<u id=\"u\"><u id=\"v\"></u></u>'; ids(r.querySelectorAll(':scope > u'))", "u"),
        ("var o = new DOMParser().parseFromString('<p id=\"p\">x</p>', 'text/html'); ids(o.querySelectorAll(':scope > body > p')) + '|' + o.querySelector(':scope').tagName", "p|HTML"),
    ])
    func itWorksOutsideThePage(code: String, expected: String) {
        #expect(Self.value(code) == expected)
    }

    @Test func inAStyleSheetItIsTheRootElement() {
        #expect(Self.value("getComputedStyle(document.documentElement).color + '|' + getComputedStyle(box).backgroundColor", rules: ":scope { color: rgb(1, 2, 3) } html { color: rgb(4, 5, 6) } :scope > div { background-color: red }") == "rgb(1, 2, 3)|rgba(0, 0, 0, 0)")
    }

    // MARK: - Helpers

    private static func value(_ code: String, rules: String = "") -> String? {
        let html: String = "<html><body><div id=\"box\"><p id=\"a\">1</p><div id=\"in\"><p id=\"b\">2</p></div><p id=\"c\">3</p></div></body></html>"
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: rules)
        return withExtendedLifetime(page, {
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.run(script: "setup", code: "var box = document.getElementById('box'), b = document.getElementById('b'); function ids(list) { return Array.from(list).map(function (e) { return e.id; }).join(); }")
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
