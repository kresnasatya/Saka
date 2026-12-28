import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS Text 3 §4.1.2: the space after the last word of a line takes no room.
@Suite(.serialized)
@MainActor
struct LineEndSpaceTests {
    private func font(_ page: BoxPage) throws -> BrowserFont {
        return page.page.tree.fontFor(try #require(page.page.firstElement(id: "x")).ref.id, zoom: 1)
    }

    private func lineCount(_ page: BoxPage) throws -> Int {
        return page.page.lineIDs(in: try #require(page.page.firstElement(id: "x"))).count
    }

    @Test(arguments: ["one two", "one <b>two</b>", "<img width=0 height=0>one two"])
    func aWordFitsWithoutRoomForItsSpace(html: String) throws {
        let page: BoxPage = BoxPage("<p id=x>\(html)</p>", "b { font-weight: normal; } #x { width: 500px; }")
        let font: BrowserFont = try font(page)
        let lead: CGFloat = html.hasPrefix("<img") ? font.spaceWidth : 0
        let width: CGFloat = lead + font.measure("one") + font.spaceWidth + font.measure("two")
        try page.set("x", "width", "\(width)px")
        page.expectSettled()
        #expect(try lineCount(page) == 1)
        try page.set("x", "width", "\(width - 0.5)px")
        page.expectSettled()
        #expect(try lineCount(page) == 2)
        try page.set("x", "width", "\(width)px")
        page.expectSettled()
        #expect(try lineCount(page) == 1)
    }

    @Test(arguments: ["float: left", "position: absolute", "white-space: nowrap; float: left"])
    func aBoxIsAsWideAsItsWords(css: String) throws {
        for size: Int in [11, 13, 16, 17, 19] {
            let page: BoxPage = BoxPage("<div id=x>Get involved now</div>", "#x { \(css); font-size: \(size)px; padding: 0 3.3px; zoom: 1.1; }")
            let word: LayoutID = try page.box("x")
            let font: BrowserFont = page.page.tree.fontFor(try #require(page.page.firstElement(id: "x")).ref.id, zoom: page.page.tree.zoom(word))
            let words: CGFloat = font.measure("Get") + font.measure("involved") + font.measure("now") + 2 * font.spaceWidth
            #expect(abs(page.page.tree.width(word) - words) < 0.01)
            #expect(try lineCount(page) == 1)
        }
    }

    @Test func rightToLeftTextEndsAtTheEdge() throws {
        let page: BoxPage = BoxPage("<p id=x>one two</p>", "#x { width: 200px; direction: rtl; }")
        let font: BrowserFont = try font(page)
        let element: ElementRef = try #require(page.page.firstElement(id: "x"))
        let line: LayoutID = try #require(page.page.lineIDs(in: element).first)
        let box: LayoutID = try page.box("x")
        let boxes: [InlineBox] = page.page.tree[line: line].content.boxes
        let first: InlineBox = try #require(boxes.first)
        let words: CGFloat = font.measure("one") + font.spaceWidth + font.measure("two")
        #expect(abs(first.geometry.x - (page.page.tree.x(box) + 200 - words)) < 0.01)
    }
}
