import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NoBreakSpaceTests {
    private func page(_ html: String, width: Int = 600) -> LayoutTestPage {
        LayoutTestPage(html: html, rules: "html { width: \(width)px; } body { display: block; } p { display: block; }")
    }

    private func lineCount(_ page: LayoutTestPage) throws -> Int {
        let paragraph: ElementRef = try #require(page.firstElement(tag: "p"))
        return page.lineIDs(in: paragraph).count
    }

    @Test(arguments: ["&nbsp;", "&#8239;", "&numsp;"])
    func wordsJoinedByOneWrapLikeOneWord(space: String) throws {
        let joined: Int = try lineCount(page("<p>a a aaaa\(space)bbbb a a</p>", width: 70))
        let oneWord: Int = try lineCount(page("<p>a a aaaaxbbbb a a</p>", width: 70))

        #expect(joined == oneWord)
        #expect(try lineCount(page("<p>a a aaaa bbbb a a</p>", width: 70)) < oneWord)
    }

    @Test func severalInARowKeepTheirWidth() throws {
        let one: LayoutTestPage = page("<p>a&nbsp;b</p>")
        let three: LayoutTestPage = page("<p>a&nbsp;&nbsp;&nbsp;b</p>")
        let short: ElementRef = try #require(one.firstElement(tag: "p"))
        let long: ElementRef = try #require(three.firstElement(tag: "p"))

        #expect(three.textWidthID(in: long) > one.textWidthID(in: short))
    }

    @Test func aParagraphWithOnlyOneIsNotEmpty() throws {
        let page: LayoutTestPage = page("<p>&nbsp;</p>")

        #expect(page.textWidthID(in: try #require(page.firstElement(tag: "p"))) > 0)
    }
}
