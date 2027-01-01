import Testing

@testable import Engine
@testable import TestSupport

// Selectors 4 §8.4
@Suite(.serialized)
@MainActor
struct ScopeSelectorTests {
    @Test func inAStyleSheetItIsTheRootElement() {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<html><body><div id=\"box\">x</div></body></html>",
            rules: ":scope { color: rgb(1, 2, 3) } html { color: rgb(4, 5, 6) } :scope > div { background-color: red }"
        )
        #expect(page.style("color", of: "html") == "rgb(1, 2, 3)")
        #expect(page.style("background-color", of: "box") == "rgba(0, 0, 0, 0)")
    }

    @Test(arguments: [(":scope", "HTML"), (":scope > body > div", "box"), (":SCOPE > body", "BODY"), ("div:scope", "")])
    func inThePageItIsTheRootElement(selector: String, expected: String) {
        #expect(LayoutTestPage(html: "<html><body><div id=\"box\"><div>x</div></div></body></html>", rules: "").found(selector) == expected)
    }
}
