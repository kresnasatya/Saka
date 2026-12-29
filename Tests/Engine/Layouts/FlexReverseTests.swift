import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexReverseTests {
    private func page(_ box: String, _ css: String = "", _ content: String = "<div id=\"a\" class=\"s\"></div><div id=\"b\" class=\"s\"></div>") -> GridPage {
        return GridPage(content, css: "html, body, div, p { margin: 0; padding: 0; } .s { width: 50px; height: 20px; } \(css)", box: "display: flex; \(box)")
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    private func places(_ page: GridPage, _ part: Int) -> [String] {
        return page.rects("a b").map({ String($0.split(separator: " ")[part]) })
    }

    // CSS Flexbox 1 §5.1 and CSS Box Alignment 3 §4.3: "start" follows the text, "flex-start" the row.
    @Test(arguments: [
        ("", "250", "200"), ("justify-content: flex-start", "250", "200"), ("justify-content: start", "50", "0"), ("justify-content: end", "250", "200"), ("justify-content: flex-end", "50", "0"), ("justify-content: left", "50", "0"), ("justify-content: right", "250", "200"), ("justify-content: center", "150", "100"), ("justify-content: space-between", "250", "0"), ("gap: 10px", "250", "190"),
        ("direction: rtl", "0", "50"), ("direction: rtl; justify-content: start", "200", "250"), ("direction: rtl; justify-content: end", "0", "50"), ("direction: rtl; justify-content: left", "0", "50"), ("direction: rtl; justify-content: right", "200", "250"),
    ])
    func aReversedRow(box: String, a: String, b: String) {
        let page: GridPage = page("flex-direction: row-reverse; \(box)")
        #expect(places(page, 0) == [a, b])
        expectSettled(page)
    }

    @Test(arguments: [("#a { margin-left: auto }", "250", "0"), ("#a { margin-right: auto }", "50", "0"), ("#b { flex: 1 }", "250", "0"), ("#a { margin-left: 30px }", "250", "170")])
    func marginsKeepTheirSide(css: String, a: String, b: String) {
        let page: GridPage = page("flex-direction: row-reverse", css)
        #expect(places(page, 0) == [a, b])
        expectSettled(page)
    }

    @Test(arguments: [
        ("", "", "20", "0"), ("height: 100px", "", "80", "60"), ("height: 100px; justify-content: start", "", "20", "0"), ("height: 100px; justify-content: left", "", "20", "0"), ("height: 100px; justify-content: end", "", "80", "60"), ("height: 100px; justify-content: flex-end", "", "20", "0"), ("height: 100px; justify-content: space-between", "", "80", "0"), ("height: 100px; row-gap: 10px", "", "80", "50"),
        ("height: 100px", "#a { margin-top: auto }", "80", "0"), ("height: 100px", "#a { flex: 1 }", "20", "0"),
    ])
    func aReversedColumn(box: String, css: String, a: String, b: String) {
        let page: GridPage = page("flex-direction: column-reverse; \(box)", css)
        #expect(places(page, 1) == [a, b])
        #expect(places(page, 0) == ["0", "0"])
        expectSettled(page)
    }

    // CSS Flexbox 1 §4.1
    @Test(arguments: [
        ("flex-flow: row-reverse", "250 0 50 20"), ("flex-flow: row-reverse; justify-content: start", "0 0 50 20"), ("flex-flow: row-reverse; direction: rtl", "0 0 50 20"), ("flex-flow: column-reverse", "0 80 50 20"), ("flex-flow: column-reverse; justify-content: flex-end", "0 0 50 20"), ("flex-flow: wrap-reverse", "0 80 50 20"), ("flex-flow: wrap-reverse; align-items: start", "0 0 50 20"), ("flex-flow: column wrap-reverse", "250 0 50 20"), ("flex-flow: column wrap-reverse; direction: rtl", "0 0 50 20"), ("flex-flow: wrap; align-items: center", "0 40 50 20"),
    ])
    func anAbsoluteChild(box: String, expected: String) {
        let page: GridPage = page("height: 100px; position: relative; \(box)", "#b { position: absolute }")
        #expect(page.rect("b") == expected)
        expectSettled(page)
    }
}
