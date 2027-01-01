import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LineHeightStyleTests {
    private static let outer: String = "#o { font-size: 20px; line-height: 2; }"

    private static func page(_ html: String, _ css: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<!DOCTYPE html><html><body>\(html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser(css).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        return page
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
        #expect(Self.page("<div id=o><p id=x>", "\(Self.outer) #x { \(css) }").style("line-height") == expected)
    }

    // CSS 2.1 §4.2: a declaration with an illegal value is ignored.
    @Test(arguments: ["-1", "-5px", "-10%", "5x", "1 2", "auto", "nan", "inf", "0x10", "1.", "calc(1 + 1px)"])
    func anInvalidValueLeavesTheEarlierOne(value: String) {
        #expect(Self.page("<div id=o><p id=x>", "\(Self.outer) #x { line-height: 3px; line-height: \(value) }").style("line-height") == "3px")
    }

    // CSS Inline 3 §5.1: a number is inherited as a number, a percentage and a length as the length they give.
    @Test(arguments: [("1.6", "51.2px"), ("160%", "25.6px"), ("1.6em", "25.6px"), ("calc(1 + 1)", "64px"), ("calc(100% + 1px)", "17px"), ("40px", "40px"), ("normal", "normal")])
    func whatAChildInherits(value: String, expected: String) {
        #expect(Self.page("<div id=a><p><span id=x>word</span>", "#a { line-height: \(value); } #x { font-size: 32px; }").style("line-height") == expected)
    }

    // CSS Fonts 4 §2.7: a font without a line height sets it to normal.
    @Test(arguments: [
        ("font: 12px/1.5 Arial", "18px"), ("font: 12px / 30px Arial", "30px"), ("font: bold 12px/150% Arial, serif", "18px"), ("font: 12px/calc(1 + 1) Arial", "24px"), ("font: 12px/normal Arial", "normal"),
        ("font: 12px Arial", "normal"), ("line-height: 5; font: 12px Arial", "normal"), ("font: 12px Arial; line-height: 5", "60px"), ("--s: 12px/3; font: var(--s) Arial", "36px"), ("font: inherit", "40px"), ("font: 12px/-1 Arial", "40px"),
    ])
    func theFontShorthandSetsIt(css: String, expected: String) {
        #expect(Self.page("<div id=o><p id=x>", "\(Self.outer) #x { \(css) }").style("line-height") == expected)
    }

    @Test(arguments: [
        ("o", "line-height: 3", "60px", "24px"), ("o", "", "normal", "normal"), ("o", "line-height: 2; line-height: -3", "40px", "16px"), ("o", "line-height: 2; font-size: 30px", "60px", "16px"),
        ("o", "font: 10px/3 serif", "30px", "24px"), ("o", "line-height: 300%", "60px", "60px"), ("x", "font-size: 40px", "40px", "80px"), ("x", "line-height: 1em", "40px", "8px"),
    ])
    func aNewStyleAttributeChangesIt(element: String, style: String, outer: String, inner: String) {
        let page: LayoutTestPage = Self.page("<div id=o style='line-height: 2'><p id=x>", "#o { font-size: 20px; } #x { font-size: 8px; }")
        #expect(page.style("line-height") == "16px")
        page.apply([[.attribute("style", of: element, to: style)]])
        #expect(page.style("line-height", of: "o") == outer)
        #expect(page.style("line-height") == inner)
    }

    // CSS Values 4 §6.1.1: a percentage and an em follow the font size the element inherits.
    @Test(arguments: ["150%", "1.5em", "calc(1em + 50%)"])
    func aRelativeHeightFollowsAnInheritedFontSize(value: String) {
        let page: LayoutTestPage = Self.page("<div id=o><p id=x>", "#o { font-size: 20px; } #x { line-height: \(value); }")
        #expect(page.style("line-height") == "30px")
        page.apply([[.attribute("style", of: "o", to: "font-size: 40px")]])
        #expect(page.style("line-height") == "60px")
    }

    // HTML §15.5.2
    @Test(arguments: ["<input id=x>", "<button id=x>b</button>"])
    func controlsDoNotInheritIt(html: String) {
        #expect(Self.page("<div id=o>\(html)", Self.outer).style("line-height") == "normal")
    }

    @Test(arguments: [("line-height: 1.5", true), ("line-height: 20px", true), ("line-height: -1", false), ("line-height: normal", true), ("font: 12px Arial", true), ("font: 12px/1.5 Arial", true), ("font: 12px/-1 Arial", false)])
    func supportsTellsWhatWorks(condition: String, expected: Bool) {
        #expect(SupportsCondition.evaluate("(\(condition))") == expected)
    }
}
