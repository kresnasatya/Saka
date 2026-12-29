import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct EmptyFontTests {
    private static func page(_ html: String) -> BoxPage {
        return BoxPage(html, "span { display: inline; }")
    }

    // CSS Fonts 4 §2.5
    @Test func textWithoutASizeTakesNoRoom() throws {
        let page: BoxPage = Self.page("<p id=x style='font-size: 0'>word</p>")
        #expect(try page.place()[3] == 0)
        let font: BrowserFont = getFont(size: 0, weight: "normal", style: "roman")
        #expect(font.measure("word") == 0 && font.linespace == 0 && font.spaceWidth == 0 && font.size == 0)
        #expect(font == getFont(size: 0, weight: "bold", style: "roman"))
        #expect(font != getFont(size: 1, weight: "normal", style: "roman"))
        #expect(font.caretOffsets("ab") == [0, 0, 0])
    }

    @Test func aLineHeightStillCounts() throws {
        #expect(try Self.page("<p id=x style='font-size: 0; line-height: 20px'>word</p>").place()[3] == 20)
    }

    @Test func textInsideCanHaveASizeAgain() throws {
        let page: BoxPage = Self.page("<p id=x><span style='font-size: 16px'>a</span></p>")
        let full: CGFloat = try page.place()[3]
        try page.set("x", "font-size", "0")
        #expect(try page.place()[3] == full)
        page.expectSettled()
    }

    @Test func textComesBackWithTheSize() throws {
        let page: BoxPage = Self.page("<p id=x>one two three</p>")
        let place: [CGFloat] = try page.place()
        for size in ["0", "16px", "0", "16px"] {
            try page.set("x", "font-size", size)
            #expect(try page.place()[3] == (size == "0" ? 0 : place[3]))
            page.expectSettled()
        }
    }
}
