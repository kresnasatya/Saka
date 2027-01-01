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

    @Test(arguments: [("visible", true), ("hidden", true), ("auto", false), ("nonsense", false)])
    func supportsTellsWhatWorks(value: String, expected: Bool) {
        #expect(DeclarationSupport.supports("content-visibility", value) == expected)
    }
}
