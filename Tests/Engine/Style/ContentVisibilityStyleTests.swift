import Testing

@testable import Engine
@testable import TestSupport

// CSS Containment 2 §4
@Suite(.serialized)
@MainActor
struct ContentVisibilityStyleTests {
    @Test(arguments: [
        ("getComputedStyle(x).contentVisibility", "visible"), ("x.style.contentVisibility = 'HIDDEN'; getComputedStyle(x).contentVisibility", "hidden"), ("x.style.contentVisibility = 'hidden'; getComputedStyle(x.firstChild).contentVisibility", "visible"),
        ("x.style.contentVisibility = 'hidden'; x.firstChild.style.contentVisibility = 'inherit'; getComputedStyle(x.firstChild).contentVisibility", "hidden"), ("x.style.cssText = 'content-visibility: hidden; all: initial'; getComputedStyle(x).contentVisibility", "visible"),
        ("x.style.contentVisibility = 'nonsense'; getComputedStyle(x).contentVisibility", "visible"), ("['visible', 'hidden', 'auto', 'nonsense'].map(function (value) { return CSS.supports('content-visibility', value); }).join()", "true,true,false,false"),
    ])
    func theValueIsKept(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><div id=x><p>word</p></div></body></html>", rules: "html, body, div, p { display: block; }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "var x = document.getElementById('x')")
        page.frame.js.engine.setGlobal("__code", .string(code))
        #expect(page.frame.js.evaluate("(0, eval)(__code)") == expected)
        withExtendedLifetime(page, {})
    }
}
