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
    ])
    func supportedDeclarationsApply(condition: String) {
        #expect(applies(condition))
    }

    @Test(arguments: [
        "(display: grid)", "(display: flex)", "(display: inline-block)", "(display: nonsense)", "(grid-area: auto)", "(gap: 1px)",
        "(color: oklch(50% 0.1 20))", "(color: color-mix(in lab, red, red))", "(color: nonsense)", "(width: 1zz)", "(width: min(1px, 2px))",
        "(-webkit-backdrop-filter: none)", "(backdrop-filter: blur(1px))", "(transform: rotate(4deg))", "(nonsense: 1)", "(color:)", "(color)", "()",
        "(position: nonsense)", "(margin: 1px nonsense)", "(border-style: wavy)", "(mix-blend-mode: hue)",
    ])
    func unsupportedDeclarationsDoNot(condition: String) {
        #expect(!applies(condition))
        #expect(applies("not \(condition)"))
    }

    // MARK: - Logic

    @Test(arguments: [
        "(color: red) and (width: 1px)", "(gap: 1px) or (color: red)", "(gap: 1px) or (row-gap: 1px) or (color: red)", "((color: red))",
        "not (gap: 1px)", "(not (gap: 1px))", "(color: red) and (not (gap: 1px))", "((gap: 1px) or (color: red)) and (width: 1px)",
        "(color: red)and (width: 1px)", "NOT (gap: 1px)", "(color: red) AND (width: 1px)", "/* a */ (color: red) /* { */ and (width: 1px)",
        "not selector(a > b)", "(gap: 1px) or (not font-tech(x))", "(gap: \"a)b{\") or (color: red)", "(color: red) or (gap: 1px)",
    ])
    func trueConditions(condition: String) {
        #expect(applies(condition))
    }

    // CSS Conditional 3 §6: a condition outside the grammar is invalid, so its rules are ignored.
    @Test(arguments: [
        "(color: red) and (gap: 1px)", "not (color: red)", "not (not (gap: 1px))", "(color: red) and (width: 1px) or (height: 1px)", "not(gap: 1px)",
        "(color: red) (width: 1px)", "(color: red) and", "and (color: red)", "color: red", "", "not", "(color: red) and not (gap: 1px)",
        "(gap: 1px) or (color: red) and (width: 1px)", "selector(a)", "(color: red) nor (width: 1px)", "(color: red) ,",
    ])
    func falseOrInvalidConditions(condition: String) {
        #expect(!applies(condition))
    }

    @Test(arguments: ["@supports (gap: 1px) { p { color: blue } @media screen { i { color: blue } } }", "@supports (color: red);", "@supports nonsense { p { color: blue } }"])
    func aSkippedBlockLeavesTheNextRule(css: String) {
        #expect(CSSParser(css + "b { color: red }").parse().rules.map({ $0.2 }) == [["color": "red"]])
    }

    @Test func absurdNestingIsFalseNotACrash() {
        let depth: Int = 50_000

        #expect(!applies(String(repeating: "(", count: depth) + "color: red" + String(repeating: ")", count: depth)))
    }
}
