import Testing

@testable import Engine

@Suite struct SupportsConditionTests {
    private func applies(_ condition: String) -> Bool {
        !CSSParser("@supports \(condition) { p { color: red } }").parse().rules.isEmpty
    }

    // MARK: - Declarations

    @Test(arguments: [
        "(color: red)", "(color:#ff0000)", "( color : red )", "(COLOR: red)", "(color: rgb(1 2 3 / 50%))", "(color: red !important)", "(--any: thing)",
        "(display: block)", "(display: none)", "(display: inline)", "(width: calc(1px + 2em))", "(width: 50%)", "(max-width: none)", "(height: auto)",
        "(margin: 0)", "(margin: 1px 2px)", "(border: 1px solid red)", "(opacity: 0.5)", "(opacity: 1)", "(transform: translate(1px, 2px))",
        "(object-fit: cover)", "(position: absolute)", "(font-weight: normal)", "(font-weight: 700)", "(aspect-ratio: 1 / 1)", "(float: left)",
        "(background: url(a.png))", "(overflow: hidden)", "(mix-blend-mode: multiply)", "(filter: blur(2px))",
        "(display: grid)", "(grid-area: auto)", "(gap: 1px)", "(gap: normal)", "(grid-gap: 1px) or (row-gap: 1px)", "(grid-template-columns: repeat(auto-fill, minmax(10px, 1fr)))", "(grid-template-columns: none)", "(grid-column: 1 / span 2)",
        "(inset: 0)", "(inset: 1px auto 5% -2px)", "(left: 50%)", "(right: auto)", "(bottom: calc(100% - 1px))",
        "(min-width: 0)", "(min-height: auto)", "(max-height: none)", "(max-width: calc(100% - 1px))", "(margin: 0 auto)", "(margin-left: auto)",
        "(align-items: center)", "(place-items: normal)", "(justify-self: auto)", "(display: grid) and (not (display: inline-grid))",
        "(display: inline-block)", "(display: flex)", "(DISPLAY: FLEX)", "(flex: 1)", "(flex: 1px)", "(flex: none)", "(flex: unset)", "(flex-flow: column wrap)", "(flex-direction: row-reverse)", "(flex-wrap: wrap-reverse)", "(flex-grow: 2)", "(flex-basis: 50%)", "(order: -1)", "(justify-content: center)", "(align-content: space-between)", "(place-content: center)", "(display: flex) and (not (display: inline-flex))",
    ])
    func supportedDeclarationsApply(condition: String) {
        #expect(applies(condition))
    }

    @Test(arguments: [
        "(display: inline-flex)", "(display: inline-grid)", "(display: nonsense)", "(gap: -1px)", "(flex: -1)", "(flex: 1 2 3 4)", "(flex-direction: nonsense)", "(flex-basis: min-content)", "(order: 1.5)", "(align-content: left)", "(justify-content: baseline)", "(rotate: 1deg)", "(grid-template-areas: none)", "(grid-column: 0)", "(grid-area: main)", "(grid-template-columns: subgrid)", "(align-items: baseline)",
        "(color: oklch(50% 0.1 20))", "(color: color-mix(in lab, red, red))", "(color: nonsense)", "(width: 1zz)", "(width: min(1px, 2px))",
        "(-webkit-backdrop-filter: none)", "(backdrop-filter: blur(1px))", "(transform: rotate(4deg))", "(nonsense: 1)", "(color:)", "(color)", "()",
        "(min-width: none)", "(max-width: auto)", "(min-width: -1px)", "(max-height: min-content)", "(inset: 1px red)", "(inset: 1px 2px 3px 4px 5px)", "(right: 5)",
        "(position: nonsense)", "(margin: 1px nonsense)", "(border-style: wavy)", "(mix-blend-mode: hue)",
    ])
    func unsupportedDeclarationsDoNot(condition: String) {
        #expect(!applies(condition))
        #expect(applies("not \(condition)"))
    }

    // MARK: - Logic

    @Test(arguments: [
        "(color: red) and (width: 1px)", "(rotate: 1deg) or (color: red)", "(rotate: 1deg) or (scale: 2) or (color: red)", "((color: red))",
        "not (rotate: 1deg)", "(not (rotate: 1deg))", "(color: red) and (not (rotate: 1deg))", "((rotate: 1deg) or (color: red)) and (width: 1px)",
        "(color: red)and (width: 1px)", "NOT (rotate: 1deg)", "(color: red) AND (width: 1px)", "/* a */ (color: red) /* { */ and (width: 1px)",
        "not selector(a > b)", "(rotate: 1deg) or (not font-tech(x))", "(rotate: \"a)b{\") or (color: red)", "(color: red) or (rotate: 1deg)",
    ])
    func trueConditions(condition: String) {
        #expect(applies(condition))
    }

    // CSS Conditional 3 §6: a condition outside the grammar is invalid, so its rules are ignored.
    @Test(arguments: [
        "(color: red) and (rotate: 1deg)", "not (color: red)", "not (not (rotate: 1deg))", "(color: red) and (width: 1px) or (height: 1px)", "not(rotate: 1deg)",
        "(color: red) (width: 1px)", "(color: red) and", "and (color: red)", "color: red", "", "not", "(color: red) and not (rotate: 1deg)",
        "(rotate: 1deg) or (color: red) and (width: 1px)", "selector(a)", "(color: red) nor (width: 1px)", "(color: red) ,",
    ])
    func falseOrInvalidConditions(condition: String) {
        #expect(!applies(condition))
    }

    @Test(arguments: ["@supports (rotate: 1deg) { p { color: blue } @media screen { i { color: blue } } }", "@supports (color: red);", "@supports nonsense { p { color: blue } }"])
    func aSkippedBlockLeavesTheNextRule(css: String) {
        #expect(CSSParser(css + "b { color: red }").parse().rules.map({ $0.2 }) == [["color": "red"]])
    }

    @Test func absurdNestingIsFalseNotACrash() {
        let depth: Int = 50_000

        #expect(!applies(String(repeating: "(", count: depth) + "color: red" + String(repeating: ")", count: depth)))
    }
}
