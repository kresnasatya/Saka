import Testing

@testable import Engine
@testable import TestSupport

// CSS Containment 2 §4
@Suite(.serialized)
@MainActor
struct ContentVisibilityStyleTests {
    @Test(arguments: [
        ("", "", "visible", "visible"), ("content-visibility: HIDDEN", "", "hidden", "visible"), ("content-visibility: hidden", "content-visibility: inherit", "hidden", "hidden"),
        ("content-visibility: hidden; all: initial", "", "visible", "visible"), ("content-visibility: nonsense", "", "visible", "visible"),
    ])
    func theValueIsKept(outer: String, inner: String, outerValue: String, innerValue: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><div id=x style=\"\(outer)\"><p id=p style=\"\(inner)\">word</p></div></body></html>", rules: "html, body, div, p { display: block; }")
        #expect(page.style("content-visibility") == outerValue)
        #expect(page.style("content-visibility", of: "p") == innerValue)
    }

    // CSS 2.1 §4.2: a declaration with an illegal value is ignored.
    @Test(arguments: [
        ("hidden", "nonsense", "hidden"), ("hidden", "hidden visible", "hidden"), ("hidden", "1", "hidden"), ("hidden", "", "hidden"), ("hidden", "VISIBLE", "visible"), ("hidden", "auto", "visible"),
        ("hidden", "initial", "visible"), ("hidden", "var(--none, visible)", "visible"), ("hidden !important", "visible", "hidden"),
    ])
    func aWrongValueIsDropped(first: String, second: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><div id=x>word</div></body></html>", rules: "html, body, div { display: block; } #x { content-visibility: \(first); content-visibility: \(second); }")
        #expect(page.style("content-visibility") == expected)
    }

    @Test(arguments: [("visible", true), ("hidden", true), ("auto", false), ("nonsense", false)])
    func supportsTellsWhatWorks(value: String, expected: Bool) {
        #expect(DeclarationSupport.supports("content-visibility", value) == expected)
    }
}
