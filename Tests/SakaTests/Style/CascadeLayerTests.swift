import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CascadeLayerTests {
    private func color(_ sheets: String...) throws -> BrowserColor {
        let page: LayoutTestPage = LayoutTestPage(html: #"<p id="x" class="c">text</p>"#, rules: "")
        page.frame.setStyleRules(defaultStyleSheet)
        for sheet: String in sheets { page.frame.appendStyleRules(CSSParser(sheet).parse().rules) }
        page.frame.setNeedsRender()
        page.frame.render()
        return try #require(page.firstElement(id: "x")).style.computed.text.color
    }

    // CSS Cascade 5 §6.4.3: layers rank by first appearance, and rules outside any layer come last.
    @Test(arguments: [
        "@layer a { p { color: red } }", "@layer a { #x { color: blue } } @layer b { p { color: red } }",
        "@layer a { #x { color: blue } } p { color: red }", "p { color: red } @layer a { #x { color: blue } }",
        "@layer b, a; @layer a { p { color: red } } @layer b { #x { color: blue } }",
        "@layer a; @layer b; @layer b { p { color: red } } @layer a { #x { color: blue } }",
        "@layer a { p { color: blue } } @layer b { p { color: red } } @layer a { #x { color: blue } }",
        "@layer a { p { color: blue } } @layer a { p { color: red } }", "@layer a { .c { color: red } p { color: blue } }",
        "@layer { #x { color: blue } } @layer { p { color: red } }", "@layer a{}@layer b{}@layer b{p{color:red}}@layer a{#x{color:blue}}",
        "@LAYER a { p { color: red } }", "@layer\na{p{color:red}}",
    ])
    func laterLayersWin(css: String) throws {
        #expect(try color(css) == BrowserColor.parse("red"))
    }

    @Test(arguments: [
        "@layer a { @layer in { #x { color: blue } } p { color: red } }", "@layer a.in { #x { color: blue } } @layer a { p { color: red } }",
        "@layer a { p { color: blue } } @layer b { p { color: red } } @layer a.in { #x { color: blue } }",
        "@layer a { @layer x, y; } @layer a.y { p { color: red } } @layer a.x { #x { color: blue } }",
        "@layer a { @layer in { p { color: blue } } } @layer in { p { color: red } } @layer a.in { #x { color: blue } }",
    ])
    func nestedLayersStayInsideTheirParent(css: String) throws {
        #expect(try color(css) == BrowserColor.parse("red"))
    }

    // CSS Cascade 5 §6.1: for important rules the earliest layer wins, and unlayered ones come last.
    @Test(arguments: [
        "@layer a { p { color: red !important } } @layer b { #x { color: blue !important } }",
        "@layer a { p { color: red !important } } #x { color: blue !important }",
        "@layer a { p { color: red !important } } #x { color: blue }",
        "@layer a { #x { color: blue } } @layer b { p { color: red !important } }",
    ])
    func importantTurnsTheOrderAround(css: String) throws {
        #expect(try color(css) == BrowserColor.parse("red"))
    }

    @Test func theOrderSpansStylesheets() throws {
        #expect(try color("@layer base, theme;", "@layer theme { p { color: red } }", "@layer base { #x { color: blue } }")
            == BrowserColor.parse("red"))
    }

    @Test func unnamedLayersOfTwoSheetsAreDifferentLayers() throws {
        #expect(try color("@layer { #x { color: blue } }", "@layer { p { color: red } }") == BrowserColor.parse("red"))
    }

    @Test func aLayerStillBeatsTheBrowserSheet() throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<b id="x">text</b>"#, rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser("@layer a { b { font-weight: normal } }").parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()

        #expect(try #require(page.firstElement(id: "x")).style.computed.text.font.weight == .normal)
    }

    // MARK: - Nesting with other groups

    @Test(arguments: [
        "@layer a { @media (min-width: 100px) { p { color: red } } p.none { color: blue } }",
        "@media (min-width: 100px) { @layer a { p { color: red } } }",
        "@media (min-width: 100px) { @media (max-width: 900px) { p { color: red } } }",
        "p { color: red } @media (min-width: 100px) { @media (max-width: 300px) { p { color: blue } } }",
        "p { color: red } @media (min-width: 1000px) { @media (max-width: 900px) { p { color: blue } } }",
        "p { color: red } @media (min-width: 1000px) { @layer a; em { color: blue } @supports (color: red) { p { color: blue } } p { color: blue } }",
        "@supports (color: red) { @layer a { #x { color: blue } } p { color: red } }",
        "@media (min-width: 100px) { @media print { p { color: blue } } p { color: red } }",
    ])
    func groupsNest(css: String) throws {
        #expect(try color(css) == BrowserColor.parse("red"))
    }

    @Test func aNestedMediaQueryFollowsAResize() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<p id="x">text</p>"#,
            rules: "p { color: blue } @media (min-width: 500px) { @layer a; @media (max-width: 900px) { p { color: red } } }"
        )
        let x: ElementRef = try #require(page.firstElement(id: "x"))
        #expect(x.style.computed.text.color == BrowserColor.parse("red"))

        page.frame.setViewport(width: 400, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        page.frame.render()

        #expect(x.style.computed.text.color == BrowserColor.parse("blue"))
    }

    // MARK: - Malformed

    @Test(arguments: [
        "@layer a, b { p { color: blue } }", "@layer a. { p { color: blue } }", "@layer .a { p { color: blue } }", "@layer a b { p { color: blue } }",
        "@layer ;", "@layer a,;", "@layer 'a' { p { color: blue } }",
    ])
    func malformedLayersAreIgnored(css: String) throws {
        #expect(try color("p { color: red } \(css)") == BrowserColor.parse("red"))
        #expect(try color("\(css) p { color: red }") == BrowserColor.parse("red"))
    }

    @Test(arguments: ["@layer a { nonsense } p { color: red }", "@media screen { 5 } p { color: red }", "@supports (color: red) { ; } p { color: red }"])
    func junkInsideAGroupDoesNotEscapeIt(css: String) {
        let rules: [RuleIndex.Rule] = CSSParser(css).parse().rules.filter({ !$0.2.isEmpty })

        #expect(rules.count == 1)
        #expect(rules.first?.0 == nil)
        #expect(!(rules.first?.1 is OriginSelector))
    }

    @Test func absurdNestingIsSkippedNotCrashed() throws {
        let depth: Int = 20_000
        let nested: String = String(repeating: "@layer a {", count: depth) + "p { color: blue }" + String(repeating: "}", count: depth)
        let dotted: String = "@layer " + Array(repeating: "a", count: depth).joined(separator: ".") + ";"

        #expect(try color(nested + dotted + "p { color: red }") == BrowserColor.parse("red"))
    }
}
