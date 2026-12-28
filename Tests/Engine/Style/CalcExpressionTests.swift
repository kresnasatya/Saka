import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CalcExpressionTests {
    private static let autoWidth: CGFloat = 400

    private func width(_ value: String, page rules: String = "") throws -> CGFloat {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div id="x">a</div>"#,
            rules: "html { width: 400px; } body { display: block; } div { display: block; width: \(value); } \(rules)"
        )
        return try blockWidth(page)
    }

    private func blockWidth(_ page: LayoutTestPage) throws -> CGFloat {
        let element: ElementRef = try #require(page.firstElement(id: "x"))
        let block: LayoutID = try #require(page.firstBlockID(in: element))
        return page.tree.width(block)
    }

    @Test(arguments: [
        ("calc(26px * 3.5)", 91), ("calc(3.5 * 26px)", 91), ("calc(10px + 20px)", 30), ("calc(50px - 20px)", 30),
        ("calc(90px / 3)", 30), ("calc(10px + 5 * 4px)", 30), ("calc((10px + 5px) * 2)", 30), ("calc(calc(10px) * 3)", 30),
        ("calc(100px - 40px - 30px)", 30), ("calc( 2*15px )", 30), ("CALC(30px)", 30), ("calc(-10px + 40px)", 30),
        ("calc(2em + 10px)", 42), ("calc(1rem * 2)", 32), ("calc(10vw - 50px)", 30), ("calc(var(--a) * var(--b))", 60),
        ("calc(10px - 40px)", 0),
    ])
    func evaluates(value: String, expected: CGFloat) throws {
        #expect(abs(try width(value, page: "#x { --a: 20px; --b: 3; }") - expected) < 0.0001)
    }

    // CSS Values 4 §10.1 and §10.9: "+" and "-" need spaces, and only numbers may multiply or divide a length.
    @Test(arguments: [
        "calc()", "calc(10px+5px)", "calc(10px -5px)", "calc(10px * 2px)", "calc(10 / 2px)", "calc(10px + 5)", "calc(5)",
        "calc(10px / 0)", "calc(10px *)", "calc(* 10px)", "calc(10px 5px)", "calc(10zz)", "calc(1e999px)",
        "calc(var(--missing) * 2)", "nope(10px)",
    ])
    func invalidExpressionsAreIgnored(value: String) throws {
        #expect(try width(value) == Self.autoWidth)
    }

    @Test func absurdNestingIsRejectedNotCrashed() throws {
        let depth: Int = 100_000
        let value: String = "calc(" + String(repeating: "(", count: depth) + "1px" + String(repeating: ")", count: depth) + ")"

        #expect(try width(value) == Self.autoWidth)
    }

    @Test func viewportUnitsInsideFollowAResize() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div id="x">a</div>"#,
            rules: "body { display: block; } div { display: block; width: calc(50vw - 10px); }"
        )
        #expect(try blockWidth(page) == 390)

        page.frame.setViewport(width: 400, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        page.frame.render()

        #expect(try blockWidth(page) == 190)
    }

    @Test func rootFontUnitsInsideFollowTheRootFont() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div id="x">a</div>"#,
            rules: """
                html { font-size: 10px; } @media (min-width: 600px) { html { font-size: 20px; } }
                body { display: block; font-size: 12px; } div { display: block; width: calc(5rem + 1px); }
                """
        )
        #expect(try blockWidth(page) == 101)

        page.frame.setViewport(width: 400, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        page.frame.render()

        #expect(try blockWidth(page) == 51)
    }
}
