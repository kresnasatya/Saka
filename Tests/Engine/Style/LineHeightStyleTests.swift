import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LineHeightStyleTests {
    private static let outer: String = "#o { font-size: 20px; line-height: 2; }"

    private static func evaluate(_ html: String, _ css: String, _ script: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<!DOCTYPE html><html><body>\(html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser(css).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        return withExtendedLifetime(page, { js.evaluate("function el(id) { return document.getElementById(id); } function get(id) { return getComputedStyle(el(id)).lineHeight; } String(\(script))") })
    }

    // CSS Inline 3 §5.1
    @Test(arguments: [
        ("", "40px"), ("line-height: normal", "normal"), ("line-height: NORMAL", "normal"), ("line-height: 1.5", "30px"), ("line-height: 1.5; font-size: 10px", "15px"), ("line-height: .5", "10px"), ("line-height: 1e1", "200px"),
        ("line-height: 150%", "30px"), ("line-height: 150%; font-size: 10px", "15px"), ("line-height: 1.5em", "30px"), ("line-height: 2rem", "32px"), ("line-height: 30px", "30px"), ("line-height: 0", "0px"), ("line-height: 0px", "0px"),
        ("line-height: calc(1em + 4px)", "24px"), ("line-height: calc(1.5 * 2)", "60px"), ("line-height: calc(50% + 1px)", "11px"), ("line-height: calc(-1)", "0px"), ("line-height: calc(0px - 4px)", "0px"),
        ("line-height: initial", "normal"), ("line-height: 3px; line-height: inherit", "40px"), ("line-height: 3px; line-height: unset", "40px"),
        ("line-height: var(--none, 3)", "60px"), ("--l: 1.25; line-height: var(--l)", "25px"), ("--l: red; line-height: var(--l)", "40px"),
        ("line-height: 3px !important; line-height: 5px", "3px"),
    ])
    func valuesAreRead(css: String, expected: String) {
        #expect(Self.evaluate("<div id=o><p id=x>", "\(Self.outer) #x { \(css) }", "get('x')") == expected)
    }

    // CSS 2.1 §4.2: a declaration with an illegal value is ignored.
    @Test(arguments: ["-1", "-5px", "-10%", "5x", "1 2", "auto", "nan", "inf", "0x10", "1.", "calc(1 + 1px)"])
    func anInvalidValueLeavesTheEarlierOne(value: String) {
        #expect(Self.evaluate("<div id=o><p id=x>", "\(Self.outer) #x { line-height: 3px; line-height: \(value) }", "get('x')") == "3px")
    }

    // CSS Inline 3 §5.1: a number is inherited as a number, a percentage and a length as the length they give.
    @Test(arguments: [("1.6", "51.2px"), ("160%", "25.6px"), ("1.6em", "25.6px"), ("calc(1 + 1)", "64px"), ("calc(100% + 1px)", "17px"), ("40px", "40px"), ("normal", "normal")])
    func whatAChildInherits(value: String, expected: String) {
        #expect(Self.evaluate("<div id=a><p><span id=x>word</span>", "#a { line-height: \(value); } #x { font-size: 32px; }", "get('x')") == expected)
    }

    // CSS Fonts 4 §2.7: a font without a line height sets it to normal.
    @Test(arguments: [
        ("font: 12px/1.5 Arial", "18px"), ("font: 12px / 30px Arial", "30px"), ("font: bold 12px/150% Arial, serif", "18px"), ("font: 12px/calc(1 + 1) Arial", "24px"), ("font: 12px/normal Arial", "normal"),
        ("font: 12px Arial", "normal"), ("line-height: 5; font: 12px Arial", "normal"), ("font: 12px Arial; line-height: 5", "60px"), ("--s: 12px/3; font: var(--s) Arial", "36px"), ("font: inherit", "40px"), ("font: 12px/-1 Arial", "40px"),
    ])
    func theFontShorthandSetsIt(css: String, expected: String) {
        #expect(Self.evaluate("<div id=o><p id=x>", "\(Self.outer) #x { \(css) }", "get('x')") == expected)
    }

    @Test(arguments: [
        ("el('o').style.lineHeight = '3'", "60px,24px"), ("el('o').style.lineHeight = ''", "normal,normal"), ("el('o').style.lineHeight = '-3'", "40px,16px"), ("el('o').style.fontSize = '30px'", "60px,16px"),
        ("el('o').style.font = '10px/3 serif'", "30px,24px"), ("el('o').style.lineHeight = '300%'", "60px,60px"), ("el('x').style.fontSize = '40px'", "40px,80px"), ("el('x').style.lineHeight = '1em'", "40px,8px"),
    ])
    func scriptsChangeIt(script: String, expected: String) {
        #expect(Self.evaluate("<div id=o style='line-height: 2'><p id=x>", "#o { font-size: 20px; } #x { font-size: 8px; }", "(function () { get('x'); \(script); return [get('o'), get('x')]; })()") == expected)
    }

    // CSS Values 4 §6.1.1: a percentage and an em follow the font size the element inherits.
    @Test(arguments: ["150%", "1.5em", "calc(1em + 50%)"])
    func aRelativeHeightFollowsAnInheritedFontSize(value: String) {
        #expect(Self.evaluate("<div id=o><p id=x>", "#o { font-size: 20px; } #x { line-height: \(value); }", "(function () { get('x'); el('o').style.fontSize = '40px'; return get('x'); })()") == "60px")
    }

    // HTML §15.5.2
    @Test(arguments: ["<input id=x>", "<button id=x>b</button>"])
    func controlsDoNotInheritIt(html: String) {
        #expect(Self.evaluate("<div id=o>\(html)", Self.outer, "get('x')") == "normal")
    }

    // CSS Conditional 3 §6.1: Saka does not lay out lines with a line height yet.
    @Test(arguments: [("line-height: 1.5", false), ("line-height: 20px", false), ("line-height: -1", false), ("line-height: normal", true), ("font: 12px Arial", true), ("font: 12px/1.5 Arial", false)])
    func supportsTellsWhatWorks(condition: String, expected: Bool) {
        #expect(SupportsCondition.evaluate("(\(condition))") == expected)
    }
}
