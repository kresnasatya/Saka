import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NotSelectorTests {
    nonisolated private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    nonisolated private static let blue: BrowserColor = BrowserColor(red: 0, green: 0, blue: 1)

    private func color(_ html: String, _ css: String, id: String = "x") throws -> BrowserColor {
        try color(LayoutTestPage(html: html, rules: css), id: id)
    }

    private func color(_ page: LayoutTestPage, id: String = "x") throws -> BrowserColor {
        try #require(page.firstElement(id: id)).style.computed.text.color
    }

    // MARK: - Matching

    @Test(arguments: [("", red), (#" data-theme="light""#, red), (#" data-theme="dark""#, blue)])
    func aRootThemeTurnsARuleOff(attribute: String, expected: BrowserColor) throws {
        let html: String = "<html\(attribute)><body><p id=\"x\" class=\"light\">a</p></body></html>"

        #expect(try color(html, "p { color: blue } :root:not([data-theme=dark]) .light { color: red }") == expected)
    }

    @Test func changingTheThemeLaterRestylesThePage() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<html><body><p id="x">a</p></body></html>"#,
            rules: "p { color: blue } :root:not([data-theme=dark]) p { color: red }"
        )
        #expect(try color(page) == Self.red)

        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "theme", code: "document.documentElement.setAttribute('data-theme', 'dark')")
        page.frame.render()

        #expect(try color(page) == Self.blue)
    }

    @Test(arguments: [
        ":not(.a, .b)", "p:not(.a):not(.b)", ":where(:not(.a, .b))", ":not(div p)", ":not(:is(.a, .b))", ":not( .a )",
        ":not(:not(p))", "p:not(:has(b))", ":not(:root)",
    ])
    func matchesWhenNothingInsideMatches(selector: String) throws {
        #expect(try color(#"<p id="x" class="c">a</p>"#, "\(selector) { color: red }") == Self.red)
    }

    @Test(arguments: [":not(.a, .c)", "p:not(.c)", ":not(body p)", ":not(p)", ":not(*)", ":not(:has(b))"])
    func staysOffWhenAnythingInsideMatches(selector: String) throws {
        #expect(try color(#"<p id="x" class="c">a<b>b</b></p>"#, "p { color: blue } \(selector)#x { color: red }") == Self.blue)
    }

    @Test func hoveringTurnsNotHoverOff() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<p id="x">a</p>"#, rules: "p { color: blue } p:not(:hover) { color: red }"
        )
        #expect(try color(page) == Self.red)

        let point: Point = page.textPoint("a", offset: 0)
        page.tab.hover(x: point.x + 1, y: point.y)
        page.frame.render()
        page.frame.render()

        #expect(try color(page) == Self.blue)
    }

    @Test func hoveringAnAncestorIsNoticed() {
        let rules: [RuleIndex.Rule] = CSSParser("div:not(:hover) p { color: red }").parse().rules

        #expect(RuleIndex(rules: rules).pointerStylesDescendants)
    }

    // MARK: - Specificity

    // Selectors 4 §15: :not() counts as its most specific argument.
    @Test func countsAsItsMostSpecificArgument() throws {
        #expect(try color(#"<p id="x" class="c">a</p>"#, "p:not(#y, i) { color: red } .c { color: blue }") == Self.red)
        #expect(try color(#"<p id="x" class="c">a</p>"#, ".c { color: blue } p:not(i) { color: red }") == Self.blue)
    }

    // MARK: - Unsupported and malformed

    @Test(arguments: [
        ":not(:last-child)", ":not(:nth-child(2))", ":not(::before)", ":not(div >)", ":not(> p)", ":not()", ":not(", ":not(.a,)", ":not(,.a)",
        ":not(.a, :nope)", ":not(:is(:nope))", ":not(:not(:nope))", ":not(.a :nope)", ":not(.a:nope)", ":not(:has(:nope))",
        #":not([a="b" i])"#, ":not",
    ])
    func anUnusableArgumentDropsOnlyItsRule(selector: String) throws {
        let css: String = "p { color: blue } p\(selector) { color: red } p { font-size: 20px }"
        let page: LayoutTestPage = LayoutTestPage(html: #"<p id="x">a</p>"#, rules: css)

        #expect(try color(page) == Self.blue)
    }
}
