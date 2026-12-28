import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AbsoluteBlockificationTests {
    private func makePage(_ rules: String, container: String = "block") -> LayoutTestPage {
        return LayoutTestPage(
            html: #"<html><body><p id="box">text <span id="x">note</span></p></body></html>"#,
            rules: "html, body { display: block; } #box { display: \(container); } \(rules)"
        )
    }

    private func display(_ page: LayoutTestPage) throws -> LayoutStyle.Display {
        return try #require(page.firstElement(id: "x")).style.computed.layout.display
    }

    // CSS 2.1 §9.7
    @Test(arguments: [
        ("", LayoutStyle.Display.block), ("display: inline;", .block), ("display: inline-block;", .block), ("display: inline-flex;", .block), ("display: inline-grid;", .grid),
        ("display: block;", .block), ("display: grid;", .grid), ("display: none;", .none), ("float: left;", .block),
    ])
    func anAbsoluteBoxIsABlock(css: String, expected: LayoutStyle.Display) throws {
        for container: String in ["block", "grid"] {
            #expect(try display(makePage("#x { position: absolute; \(css) }", container: container)) == expected)
        }
    }

    @Test(arguments: ["static", "relative", "sticky", "nonsense"])
    func otherBoxesStayInline(position: String) throws {
        #expect(try display(makePage("#x { position: \(position); }")) == .inline)
    }

    @Test func theBoxFollowsItsPosition() throws {
        let page: LayoutTestPage = makePage("")
        let x: ElementRef = try #require(page.firstElement(id: "x"))
        for (value, expected) in [("absolute", LayoutStyle.Display.block), ("static", .inline), ("absolute", .block)] {
            setInlineStyle(x, property: "position", value: value)
            page.frame.setNeedsStyle(x.ref)
            page.frame.render()
            #expect(try display(page) == expected, "position: \(value)")
        }
    }
}
