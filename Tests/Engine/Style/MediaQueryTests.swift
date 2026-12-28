import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct MediaQueryTests {
    private func applies(_ query: String) throws -> Bool {
        let page: LayoutTestPage = LayoutTestPage(html: #"<p id="x">a</p>"#, rules: "@media \(query) { p { color: red } }")
        return try color(page) == BrowserColor.parse("red")
    }

    private func color(_ page: LayoutTestPage) throws -> BrowserColor {
        try #require(page.firstElement(id: "x")).style.computed.text.color
    }

    // MARK: - Logic

    @Test(arguments: [
        "not print", "not all and (min-width: 900px)", "not screen and (max-width: 100px)", "not (min-width: 900px)", "NOT ALL AND (MIN-WIDTH: 900PX)",
        "(min-width: 100px) and (max-width: 900px)", "screen and (min-width: 100px) and (max-width: 900px) and (min-height: 1px)",
        "(min-width: 900px) or (max-width: 900px)", "((min-width: 100px) and (max-width: 200px)) or (width: 800px)", "((min-width: 100px))",
        "(not (min-width: 900px))", "(min-width: 100px) and (not (min-width: 900px))", "all and (not (min-width: 900px))",
        "print, screen", "print, (min-width: 100px)", "(min-width: 900px), (max-width: 900px)", "(example, all,), screen", ", screen",
        "", "all", "only screen", "only all and (min-width: 1px)", "/* a */ screen /* , */ and /* b */ (min-width: 1px)",
        "not (hover: none)", "(min-width: 900px) or (nonsense) or (min-width: 100px)", "(min-width:100px)and (max-width:900px)",
    ])
    func trueQueries(query: String) throws {
        #expect(try applies(query))
    }

    // Media Queries 4 §3.2: a query outside the grammar becomes "not all", and only that query of a list.
    @Test(arguments: [
        "print", "not all", "not screen", "tv", "not all and (min-width: 100px)", "not (min-width: 100px)", "(min-width: 100px) and (max-width: 200px)",
        "(min-width: 900px) or (max-width: 100px)", "print, tv", "screen (min-width: 1px)", "screen and", "and (min-width: 1px)", "screen or (min-width: 1px)",
        "(min-width: 1px) and (min-width: 1px) or (min-width: 1px)", "screen and (min-width: 1px) or (min-width: 1px)", "only (min-width: 1px)", "not", "only",
        "min-width: 1px", "(min-width: 1px", "not not (min-width: 900px)", "or", "screen and(min-width: 1px)", "(min-width: 1px) screen", "not screen and (min-width: 1px)",
    ])
    func falseOrInvalidQueries(query: String) throws {
        #expect(try !applies(query))
    }

    // Media Queries 4 §3.1: an unknown feature is neither true nor false, so "not" does not make it apply.
    @Test(arguments: ["(nonsense)", "(nonsense: 1)", "(min-width: potato)", "(hover: potato)", "(min-nonsense: 1px)", "selector(a)", "()", "(min-width)", "(min-hover: hover)"])
    func unknownFeaturesNeverApply(feature: String) throws {
        #expect(try !applies(feature))
        #expect(try !applies("not \(feature)"))
        #expect(try !applies("not all and \(feature)"))
        #expect(try applies("not (\(feature) and (min-width: 900px))"))
    }

    // MARK: - Ranges

    @Test(arguments: [
        ("(width >= 800px)", true), ("(width > 800px)", false), ("(width <= 800px)", true), ("(width < 800px)", false), ("(width = 800px)", true),
        ("(800px <= width)", true), ("(800px < width)", false), ("(800px >= width)", true), ("(50rem = width)", true), ("(width>=40rem)", true),
        ("(100px < width < 900px)", true), ("(40rem <= width < 50rem)", false), ("(900px > width > 100px)", true), ("(900px >= width >= 800px)", true),
        ("(100px < width > 900px)", false), ("(100px = width = 100px)", false), ("(100px < width = 800px)", false), ("(width > = 1px)", false),
        ("(width => 1px)", false), ("(width)", true), ("(height)", true), ("(height >= 600px)", true), ("(height > 600px)", false), ("(min-width >= 1px)", false),
        ("(max-height: 599px)", false), ("(max-height: 600px)", true), ("(min-height: 40rem)", false), ("(height: 600px)", true), ("(width > -1px)", true),
        ("(1px < 2px)", false), ("(width > calc(40rem + 1px))", true), ("(min-width: calc(50rem + 1px))", false),
    ])
    func ranges(query: String, expected: Bool) throws {
        #expect(try applies(query) == expected)
    }

    // MARK: - Features

    @Test(arguments: [
        ("(hover: hover)", true), ("(hover)", true), ("(hover: none)", false), ("(any-hover: hover)", true), ("(pointer: fine)", true), ("(pointer: coarse)", false),
        ("(any-pointer: fine)", true), ("(orientation: landscape)", true), ("(orientation: portrait)", false), ("(orientation)", true),
        ("(prefers-reduced-motion: no-preference)", true), ("(prefers-reduced-motion: reduce)", false), ("(prefers-reduced-motion)", false),
        ("(prefers-contrast: more)", false), ("(scripting: enabled)", true), ("(scripting: none)", false), ("(inverted-colors: inverted)", false),
        ("(forced-colors: active)", false), ("(forced-colors: none)", true), ("(forced-colors)", false), ("(prefers-color-scheme: light)", true),
        ("(prefers-color-scheme: dark)", false), ("(prefers-color-scheme)", true), ("not all and (prefers-color-scheme: dark)", true),
        ("not all and (hover: hover)", false),
        ("(resolution: 1dppx)", true), ("(min-resolution: 96dpi)", true), ("(min-resolution: 1.5x)", false), ("(max-resolution: 1.5dppx)", true), ("(resolution >= 2dppx)", false), ("(resolution)", true),
        ("(min-resolution: 1px)", false), ("(max-resolution: 40dpcm)", true), ("(-webkit-min-device-pixel-ratio: 1)", true), ("(-webkit-max-device-pixel-ratio: 0.5)", false), ("(-webkit-device-pixel-ratio: 1)", true),
    ])
    func features(query: String, expected: Bool) throws {
        #expect(try applies(query) == expected)
    }

    // MARK: - Resizing

    @Test(arguments: ["not all and (min-width: 500px)", "(width < 500px)", "(min-width: 100px) and (max-width: 499px)", "print, (max-width: 499px)", "(orientation: portrait)"])
    func aResizeTurnsQueriesOnAndOff(query: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<p id="x">a</p>"#, rules: "p { color: blue } @media \(query) { p { color: red } }")
        #expect(try color(page) == BrowserColor.parse("blue"))

        for (width, expected): (CGFloat, String) in [(400, "red"), (800, "blue")] {
            page.frame.setViewport(width: width, height: 600)
            page.frame.setNeedsViewportResize()
            page.frame.render()
            #expect(try color(page) == BrowserColor.parse(expected))
        }
    }

    @Test func anIframeThatGetsItsWidthChecksItsQueriesAgain() throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<p id="x">a</p>"#, rules: "p { color: blue } @media (max-width: 499px) { p { color: red } }")

        page.frame.setViewport(width: 400, height: 600)
        page.frame.setNeedsRender()
        page.frame.render()

        #expect(try color(page) == BrowserColor.parse("red"))
    }

    // MARK: - Sheets

    @Test func aQueryThatCanNeverMatchLeavesNoRules() {
        #expect(CSSParser("@media print { p { color: red } @media screen { i { color: red } } } b { color: red }").parse().rules.count == 1)
        #expect(CSSParser("@media (hover: none), print { p { color: red } }").parse().rules.isEmpty)
    }

    @Test func absurdNestingIsUnknownNotACrash() throws {
        let depth: Int = 50_000

        #expect(try !applies(String(repeating: "(", count: depth) + "width > 1px" + String(repeating: ")", count: depth)))
        #expect(try applies(String(repeating: "print,", count: depth) + "screen"))
    }
}
