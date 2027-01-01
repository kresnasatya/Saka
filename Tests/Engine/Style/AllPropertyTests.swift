import Testing

@testable import Engine
@testable import TestSupport

// CSS Cascading 4 §3.2
@Suite(.serialized)
@MainActor
struct AllPropertyTests {
    private static let rules: String = """
        html, body, div { display: block; }
        #p { width: 50%; padding: 3px; color: green; font: italic bold 20px serif; border: 2px solid red; opacity: 0.5; transform: translate(4px, 5px); cursor: pointer; }
        #x { display: block; width: 70px; margin: 9px; color: blue; border-radius: 6px; overflow: hidden; cursor: text; pointer-events: none; direction: rtl; font-weight: bold; --mine: 1; }
        """

    // MARK: - Keywords

    @Test(arguments: [
        ("initial", "display", "inline"), ("initial", "width", "auto"), ("initial", "margin-top", "0px"), ("initial", "color", "rgb(0, 0, 0)"), ("initial", "font-size", "16px"), ("initial", "font-weight", "400"),
        ("initial", "border-top-left-radius", "0px"), ("initial", "overflow-x", "visible"), ("initial", "opacity", "1"),
        ("unset", "display", "inline"), ("unset", "width", "auto"), ("unset", "color", "rgb(0, 128, 0)"), ("UNSET", "font-style", "italic"), ("unset", "border-top-left-radius", "0px"),
        ("inherit", "display", "block"), ("inherit", "width", "50%"), ("inherit", "padding-left", "3px"), ("inherit", "color", "rgb(0, 128, 0)"), ("inherit", "border-left-width", "2px"),
        ("inherit", "border-top-left-radius", "0px"), ("inherit", "opacity", "0.5"), ("inherit", "transform", "matrix(1, 0, 0, 1, 4, 5)"), ("inherit", "margin-top", "0px"),
    ])
    func everyPropertyIsReset(keyword: String, name: String, expected: String) throws {
        #expect(try value(name, style: "all: \(keyword)") == expected)
    }

    @Test(arguments: ["initial", "inherit", "unset"])
    func directionAndCustomPropertiesStay(keyword: String) throws {
        #expect(try value("direction", style: "all: \(keyword)") == "rtl")
        #expect(page(style: "all: \(keyword)").style("--mine") == "1")
    }

    @Test(arguments: [("initial", "auto"), ("unset", "pointer"), ("inherit", "pointer")])
    func thePointerIsResetToo(keyword: String, cursor: String) {
        let page: LayoutTestPage = page(style: "all: \(keyword)")
        #expect(page.style("cursor") == cursor)
        #expect(page.style("pointer-events") == "auto")
    }

    // MARK: - The cascade

    @Test(arguments: [
        ("all: initial; color: red", "color", "rgb(255, 0, 0)"), ("color: red; all: initial", "color", "rgb(0, 0, 0)"), ("color: red !important; all: initial", "color", "rgb(255, 0, 0)"),
        ("color: red; all: initial !important", "color", "rgb(0, 0, 0)"), ("--k: initial; all: var(--k)", "width", "auto"), ("--k: nonsense; all: var(--k)", "width", "auto"),
        ("all: red", "width", "70px"), ("all: initial initial", "width", "70px"), ("all: revert", "width", "70px"), ("all: revert-layer", "width", "70px"), ("all:", "width", "70px"),
    ])
    func itIsAShorthand(style: String, name: String, expected: String) throws {
        #expect(try value(name, style: style) == expected)
    }

    @Test func aStrongerRuleStillWins() throws {
        #expect(try value("width", style: "", rules: "div { all: unset; } #x.none { all: unset; }") == "70px")
        #expect(try value("width", style: "", rules: "#x#x { all: unset; }") == "auto")
        #expect(try value("width", style: "", rules: "#x#x { all: unset; } #x#x { width: 5px; }") == "5px")
    }

    @Test(arguments: [("inherit", true), ("unset", true), ("revert", false), ("red", false), ("", false)])
    func supportsTellsWhatWorks(value: String, expected: Bool) {
        #expect(DeclarationSupport.supports("all", value) == expected)
    }

    // MARK: - Changes

    @Test func aChangeOfTheParentReachesTheChild() {
        let inheriting: LayoutTestPage = page(style: "all: inherit")
        #expect(inheriting.style("padding-left") == "3px")
        inheriting.apply([[.attribute("style", of: "p", to: "padding-left: 30px")]])
        #expect(inheriting.style("padding-left") == "30px")

        let reset: LayoutTestPage = page(style: "all: initial")
        #expect(reset.style("display") == "inline")
        reset.apply([[.attribute("style", of: "x", to: "")]])
        #expect(reset.style("display") == "block")
    }

    private func page(style: String, rules: String = "") -> LayoutTestPage {
        return LayoutTestPage(html: "<html><body><div id=p><div id=x style=\"\(style)\">word</div></div></body></html>", rules: Self.rules + rules)
    }

    private func value(_ name: String, style: String, rules: String = "") throws -> String? {
        let page: LayoutTestPage = page(style: style, rules: rules)
        return StyleText.value(name, in: try #require(page.firstElement(id: "x")).style.computed)
    }
}
