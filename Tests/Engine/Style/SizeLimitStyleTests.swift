import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct SizeLimitStyleTests {
    // CSS Sizing 3 §3.1.2 and §3.1.3
    @Test(arguments: [
        ("", "min-width", "0px"), ("", "min-height", "0px"), ("", "max-width", "none"), ("", "max-height", "none"), ("min-width: auto", "min-width", "0px"),
        ("min-width: 5px", "min-width", "5px"), ("MIN-WIDTH: 5PX", "min-width", "5px"), ("min-height: 50%", "min-height", "50%"), ("max-width: calc(100% - 10px)", "max-width", "calc(100% - 10px)"), ("max-height: 0", "max-height", "0px"), ("font-size: 10px; max-height: 2em", "max-height", "20px"),
        ("min-width: 5px /* a */", "min-width", "5px"), ("--w: 7px; min-width: var(--w)", "min-width", "7px"), ("max-width: 5px; max-width: none", "max-width", "none"), ("min-width: 5px; min-width: initial", "min-width", "0px"),
    ])
    func valuesAreReadAndGivenBack(css: String, name: String, expected: String) {
        #expect(Self.computed(css, name) == expected)
    }

    @Test(arguments: [
        ("min-width: 5px; min-width: -5px", "min-width", "5px"), ("min-width: 5px; min-width: none", "min-width", "5px"), ("max-width: 5px; max-width: auto", "max-width", "5px"), ("max-width: 5px; max-width: -1%", "max-width", "5px"),
        ("max-width: 5px; max-width: 6", "max-width", "5px"), ("max-width: 5px; max-width: 6px 7px", "max-width", "5px"), ("max-height: 5px; max-height: min(1px, 2px)", "max-height", "5px"), ("max-height: 5px; max-height: min-content", "max-height", "5px"),
        ("max-height: 5px; max-height: ", "max-height", "5px"), ("max-height: 5px; max-height: infpx", "max-height", "5px"),
    ])
    func aWrongValueIsDropped(css: String, name: String, expected: String) {
        #expect(Self.computed(css, name) == expected)
    }

    @Test func aMissingBracketIsAWrongValue() {
        #expect(InlineStyle("max-height: 5px; max-height: calc(1px").value("max-height") == "5px")
    }

    // CSS Sizing 3 §3.2: "auto" stays for the items of a grid.
    @Test func anItemKeepsItsAutomaticMinimum() {
        let page: LayoutTestPage = Self.page("<div id=\"g\"><i id=\"x\"></i></div>", rules: "#g { display: grid }")
        #expect(page.frame.js.evaluate("getComputedStyle(document.getElementById('x')).minWidth") == "auto")
    }

    @Test func aChildCanInheritThem() {
        let page: LayoutTestPage = Self.page("<div id=\"p\"><i id=\"x\"></i></div>", rules: "#p { min-width: 3px; max-height: 4%; margin-left: auto } #x { min-width: inherit; max-height: inherit; max-width: inherit; margin-left: inherit }")
        #expect(page.frame.js.evaluate("var c = getComputedStyle(document.getElementById('x')); [c.minWidth, c.maxHeight, c.maxWidth].join()") == "3px,4%,none")
        #expect(page.firstElement(id: "x")?.style.computed.changed(from: .initial).contains(.marginLeft) == true)
    }

    @Test(arguments: ["min-width: 1px", "min-height: 1px", "max-height: 1px", "max-width: 1px", "margin-left: auto", "margin-right: auto", "margin-top: auto", "margin-bottom: auto"])
    func eachChangeIsNoticed(css: String) throws {
        let page: LayoutTestPage = Self.page("<i id=\"x\"></i><i id=\"y\"></i>", rules: "#x { \(css) }")
        let changed: ComputedStyle = try #require(page.firstElement(id: "x")).style.computed
        let plain: ComputedStyle = try #require(page.firstElement(id: "y")).style.computed
        #expect(changed.changed(from: plain).map(\.cssName) == [String(css.prefix(while: { $0 != ":" }))])
    }

    // MARK: - Used margins

    // CSSOM §9: the value of a margin is the used one.
    @Test(arguments: [
        ("width: 100px; margin: 0 auto", "margin-left", "150px"), ("width: 100px; margin: 0 auto", "margin-right", "150px"), ("width: 100px; margin: 0 auto", "margin", "0px 150px"), ("width: 100px; margin: auto 10px auto auto", "margin-left", "290px"),
        ("width: 100px; margin: auto", "margin-top", "0px"), ("width: 500px; margin: 0 auto", "margin-left", "0px"), ("margin-left: 7px", "margin-left", "7px"), ("display: none; margin-left: auto", "margin-left", "auto"),
        ("width: 100px; padding: 0 9px; border: 1px solid red; margin-left: auto", "margin-left", "280px"), ("float: left; width: 10px; margin: auto", "margin-left", "0px"),
    ])
    func anAutomaticMarginHasAUsedValue(css: String, name: String, expected: String) {
        let page: LayoutTestPage = Self.page("<div id=\"c\"><div id=\"x\">a</div></div>", rules: "div { display: block } #c { width: 400px } #x { \(css) }")
        #expect(page.frame.js.evaluate("getComputedStyle(document.getElementById('x')).getPropertyValue('\(name)')") == expected)
    }

    // MARK: - Helpers

    private static func page(_ html: String, rules: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: "html, body { display: block } \(rules)")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }

    private static func computed(_ css: String, _ name: String) -> String? {
        let page: LayoutTestPage = page("<i id=\"x\"></i>", rules: "#x { \(css) }")
        return withExtendedLifetime(page, { page.frame.js.evaluate("getComputedStyle(document.getElementById('x')).getPropertyValue('\(name)')") })
    }
}
