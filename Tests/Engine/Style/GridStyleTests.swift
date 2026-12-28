import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridStyleTests {
    private func computed(_ name: String, css: String, rules: String = "") throws -> String? {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<html><body><div id="x">a</div></body></html>"#,
            rules: "html, body { display: block; } #x { \(css) } \(rules)"
        )
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page.frame.js.evaluate("getComputedStyle(document.getElementById('x')).getPropertyValue('\(name)')")
    }

    // MARK: - Values

    // CSS Grid 1 §7.2
    @Test(arguments: [
        ("", "none"), ("none", "none"), ("30px auto", "30px auto"), ("1fr 2.5fr", "1fr 2.5fr"), ("25% 10px", "25% 10px"), ("  1fr\n\t2fr  ", "1fr 2fr"), ("30PX AUTO", "30px auto"),
        ("0 auto", "0px auto"), ("calc(10px + 5px) 1fr", "15px 1fr"), ("calc(50% - 5px) 1fr", "calc(50% - 5px) 1fr"), ("min-content max-content", "min-content max-content"), ("2em 1fr", "40px 1fr"),
        ("1fr /* a */ 2fr/**/3fr", "1fr 2fr 3fr"),
    ])
    func columnsAreReadWhole(value: String, expected: String) throws {
        let declaration: String = value.isEmpty ? "" : "grid-template-columns: \(value);"
        #expect(try computed("grid-template-columns", css: "font-size: 20px; \(declaration)") == expected)
    }

    // CSS Grid 1 §7.2.1 and §7.2.3
    @Test(arguments: [
        ("minmax(100px, 1fr)", "minmax(100px, 1fr)"), ("MINMAX( auto ,1fr )", "1fr"), ("minmax(10%,min-content)auto", "minmax(10%, min-content) auto"), ("repeat(2, 1fr 10px)", "1fr 10px 1fr 10px"), ("5px repeat(2,minmax(0,1fr)) 6px", "5px minmax(0px, 1fr) minmax(0px, 1fr) 6px"),
        ("repeat(auto-fill, minmax(calc(10px * 2), 1fr))", "repeat(auto-fill, minmax(20px, 1fr))"), ("5px repeat(auto-fit, 10px 20px) repeat(2, 6px)", "5px repeat(auto-fit, 10px 20px) 6px 6px"),
    ])
    func rangesAndRepetitionsAreRead(value: String, expected: String) throws {
        #expect(try computed("grid-template-columns", css: "grid-template-columns: \(value)") == expected)
    }

    // CSS Grid 1 §10.1
    @Test(arguments: [
        ("gap: 6px", "6px", "6px"), ("gap: 6px 10%", "6px", "10%"), ("row-gap: 3px", "3px", "normal"), ("column-gap: calc(1px + 2px)", "normal", "3px"), ("gap: 5px; column-gap: normal", "5px", "normal"), ("", "normal", "normal"),
    ])
    func gapsAreRead(css: String, row: String, column: String) throws {
        #expect(try computed("row-gap", css: css) == row)
        #expect(try computed("column-gap", css: css) == column)
    }

    // CSS Grid 1 §8.3 and §8.4
    @Test(arguments: [
        ("grid-column: 2", "auto", "2", "auto", "auto"), ("grid-column: 1 / 3", "auto", "1", "auto", "3"), ("grid-column: 1/-1", "auto", "1", "auto", "-1"), ("grid-row: 2 / span 3", "2", "auto", "span 3", "auto"),
        ("grid-row: SPAN 2", "span 2", "auto", "auto", "auto"), ("grid-column: 2 span", "auto", "span 2", "auto", "auto"), ("grid-area: 1", "1", "auto", "auto", "auto"), ("grid-area: 1 / 2", "1", "2", "auto", "auto"),
        ("grid-area: 1 / 2 / 3 / 4", "1", "2", "3", "4"), ("grid-row-start: -2; grid-column-end: +5", "-2", "auto", "auto", "5"),
        ("grid-column: 99999999999999999999 / span 99999999999999999999", "auto", "10001", "auto", "span 10000"),
    ])
    func placesAreRead(css: String, rowStart: String, columnStart: String, rowEnd: String, columnEnd: String) throws {
        #expect(try computed("grid-row-start", css: css) == rowStart)
        #expect(try computed("grid-column-start", css: css) == columnStart)
        #expect(try computed("grid-row-end", css: css) == rowEnd)
        #expect(try computed("grid-column-end", css: css) == columnEnd)
    }

    @Test(arguments: [
        ("gap: 6px", "gap", "6px"), ("gap: 6px 7px", "gap", "6px 7px"), ("grid-column: 2", "grid-column", "2"), ("grid-row: 1 / 3", "grid-row", "1 / 3"), ("grid-row-end: 3", "grid-row", "auto / 3"),
        ("grid-area: 1 / 2", "grid-area", "1 / 2"), ("grid-area: auto / auto / 2", "grid-area", "auto / auto / 2"), ("", "grid-area", "auto"),
    ])
    func shorthandsAreGivenBack(css: String, name: String, expected: String) throws {
        #expect(try computed(name, css: css) == expected)
    }

    // MARK: - Wrong values

    @Test(arguments: [
        "-5px auto", "30px -1fr", "1fr nonsense", "30zz", "1px, 2px", "1px / 2px", "1fr)", "auto none", "infpx", "nanfr", "[main] 1fr", "\"a b\"", "5",
        "minmax(1fr, 10px)", "minmax(10px)", "minmax(1px, 2px, 3px)", "minmax(-1px, 1fr)", "minmax(1px 2px)", "minmax()", "repeat(0, 1px)", "repeat(-1, 1px)", "repeat(1.5, 1px)", "repeat(2)", "repeat(2, )", "repeat(2 1px)", "repeat(2, 1px, 2px)", "repeat(2, none)",
        "repeat(2, repeat(2, 1px))", "repeat(auto-fill, 1fr)", "repeat(auto-fill, auto)", "repeat(auto-fill, minmax(auto, 1fr))", "repeat(auto-fill, 1px) 1fr", "auto repeat(auto-fit, 1px)", "repeat(auto-fill, 1px) repeat(auto-fit, 1px)", "repeat(auto, 1px)", "fit-content(1px)",
    ])
    func aWrongColumnListKeepsTheOneBefore(value: String) throws {
        #expect(try computed("grid-template-columns", css: "grid-template-columns: 7px 8px; grid-template-columns: \(value)") == "7px 8px")
    }

    @Test(arguments: [
        ("grid-column", "0"), ("grid-column", "span 0"), ("grid-column", "span -1"), ("grid-column", "1.5"), ("grid-column", "1 2"), ("grid-column", "span"), ("grid-column", "1 / 2 / 3"), ("grid-column", "1 /"), ("grid-column", "/ 1"),
        ("grid-column", "main"), ("grid-area", "1 / 2 / 3 / 4 / 5"), ("grid-area", "1 / 0"), ("grid-column-start", "1 / 2"), ("grid-column-start", "0"), ("grid-column-start", "- 1"),
    ])
    func aWrongPlaceKeepsTheOneBefore(name: String, value: String) throws {
        #expect(try computed("grid-column-start", css: "grid-column-start: 4; \(name): \(value)") == "4")
    }

    @Test(arguments: ["-1px", "auto", "1px 2px 3px", "6", "1px / 2px", "1fr"])
    func aWrongGapKeepsTheOneBefore(value: String) throws {
        #expect(try computed("row-gap", css: "gap: 4px; gap: \(value)") == "4px")
    }

    @Test(arguments: ["calc(1px", "1fr calc(1px + (2px)"])
    func aMissingBracketIsAWrongValue(value: String) {
        #expect(InlineStyle("grid-template-columns: 7px 8px; grid-template-columns: \(value)").value("grid-template-columns") == "7px 8px")
    }

    @Test func aWrongValueLeavesTheNextDeclaration() throws {
        #expect(try computed("width", css: "display: grid; grid-template-columns: [a; width: 9px], ]; gap: ; width: 70px") == "70px")
    }

    @Test(arguments: ["initial", "unset", "revert"])
    func aWideKeywordTakesTheValueAway(keyword: String) throws {
        #expect(try computed("grid-template-columns", css: "grid-template-columns: 1fr; grid-template-columns: \(keyword)") == "none")
        #expect(try computed("grid-row-start", css: "grid-area: 3; grid-area: \(keyword)") == "auto")
    }

    // MARK: - Cascade

    @Test func importantWins() throws {
        #expect(try computed("column-gap", css: "gap: 3px !important; gap: 9px") == "3px")
        #expect(try computed("grid-template-columns", css: "grid-template-columns: 1fr 2fr !important; grid-template-columns: 9px") == "1fr 2fr")
    }

    // CSS Variables 1 §3
    @Test(arguments: [
        ("--c: 30px auto; grid-template-columns: var(--c) 1fr", "grid-template-columns", "30px auto 1fr"), ("--g: 4px 5px; gap: var(--g)", "column-gap", "5px"), ("--l: 2; grid-area: 1 / var(--l)", "grid-column-start", "2"),
        ("--c: nonsense; grid-template-columns: var(--c)", "grid-template-columns", "none"), ("--g: 1 2 3; gap: 9px; gap: var(--g)", "row-gap", "normal"), ("grid-template-columns: var(--none)", "grid-template-columns", "none"),
    ])
    func variablesWork(css: String, name: String, expected: String) throws {
        #expect(try computed(name, css: css) == expected)
    }

    // CSS Values 4 §6.1.1
    @Test(arguments: ["auto", "minmax(10px,1fr)"])
    func aFontRelativeColumnFollowsTheFont(rest: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<html><body><div id="x">a</div></body></html>"#, rules: "html, body, #x { display: block; } #x { grid-template-columns: 2em \(rest); }")
        let body: ElementRef = try #require(page.firstElement(tag: "body"))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        let read: String = "getComputedStyle(document.getElementById('x')).gridTemplateColumns"
        for size in [10, 30] {
            setInlineStyle(body, property: "font-size", value: "\(size)px")
            page.frame.setNeedsStyle(body.ref)
            #expect(page.frame.js.evaluate(read) == "\(size * 2)px \(rest.replacingOccurrences(of: ",", with: ", "))")
        }
    }

    @Test func aFontRelativeRangeFollowsTheFont() throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<html><body><div id="x">a</div></body></html>"#, rules: "html, body, #x { display: block; } #x { grid-template-columns:repeat(auto-fill,minmax(3em,1fr)); }")
        let body: ElementRef = try #require(page.firstElement(tag: "body"))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        for size in [10, 30] {
            setInlineStyle(body, property: "font-size", value: "\(size)px")
            page.frame.setNeedsStyle(body.ref)
            #expect(page.frame.js.evaluate("getComputedStyle(document.getElementById('x')).gridTemplateColumns") == "repeat(auto-fill, minmax(\(size * 3)px, 1fr))")
        }
    }

    @Test func aScriptWritesAndReadsTheValues() throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<html><body><div id="x">a</div></body></html>"#, rules: "html, body, #x { display: block; }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        let code: String = """
            var s = document.getElementById('x').style; s.gridTemplateColumns = '1fr 2fr'; s.gridTemplateColumns = 'nonsense'; s.gap = '1px 2px'; s.gridArea = '1 / 2'; s.gap = '-1px'; \
            var all = [s.gridTemplateColumns, s.gap, s.rowGap, s.gridColumnStart, s.gridColumn, s.gridArea]; s.gap = ''; all.concat([s.gap, s.rowGap]).join('|')
            """
        #expect(page.frame.js.evaluate(code) == "1fr 2fr|1px 2px|1px|2|2|1 / 2||")
    }
}
