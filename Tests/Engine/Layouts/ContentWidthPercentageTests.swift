import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS Sizing 3 §5.2.1: a percentage for margin or padding counts as 0 while a width is found from the content.
@Suite(.serialized)
@MainActor
struct ContentWidthPercentageTests {
    @Test(arguments: [
        "<div id=t style='margin: 0 5%; padding: 0 10%'>abc</div>",
        "<div style='width: 50px; padding: 0 10%'></div><p id=t>abc</p>",
        "<div style='width: 50px; box-sizing: border-box; padding: 0 10%'></div><p id=t>abc</p>",
        "<div id=t style='min-width: 90px; box-sizing: border-box; padding: 0 10%'>abc</div>",
        "<div style='zoom: 2; padding: 0 10%'><p id=t>abc</p></div>",
    ])
    func blocks(html: String) throws {
        try Self.expectNoRoom(html)
    }

    @Test(arguments: [
        "<b id=t style='margin: 0 5%; padding: 0 10%'>abc</b>",
        "one <b style='margin: 0 5%; padding: 0 10%'>two</b> <i id=t>abc</i>",
        "<b id=t style='display: inline-block; margin: 0 5%; padding: 0 10%'>abc</b>",
        "<b style='display: inline-block; width: 50px; padding: 0 10%'></b><p id=t>abc</p>",
    ])
    func lines(html: String) throws {
        try Self.expectNoRoom(html)
    }

    @Test(arguments: [
        "<img width=50 style='margin: 0 5%; padding: 0 10%'><p id=t>abc</p>",
        "<img width=50 style='display: block; margin: 0 5%'><p id=t>abc</p>",
        "<img width=50 style='display: block; padding: 0 10%'><p id=t>abc</p>",
        "<p style='white-space: nowrap'><i id=t>abc</i><img style='width: 50%; padding: 0 10%'></p>",
        "<input style='padding: 0 10%'><p id=t>abc</p>",
        "<button style='padding: 0 10%'>label</button><p id=t>abc</p>",
        "<button><input style='padding: 0 10%'></button><p id=t>abc</p>",
        "<canvas width=50 height=10 style='padding: 0 10%'></canvas><p id=t>abc</p>",
    ])
    func replacedElements(html: String) throws {
        try Self.expectNoRoom(html)
    }

    @Test(arguments: [
        "<div style='display: table; width: 60px; box-sizing: border-box; padding: 0 10%'>ab</div><p id=t>abc</p>",
        "<div style='display: table'><div style='display: table-row'><div style='display: table-cell; width: 60px; padding: 0 10%'>ab</div></div></div><p id=t>abc</p>",
        "<div style='display: table'><div style='display: table-row'><div id=t style='display: table-cell; padding: 0 10%'>abc</div></div></div>",
    ])
    func tables(html: String) throws {
        try Self.expectNoRoom(html)
    }

    @Test(arguments: [
        "<div style='display: grid; grid-template-columns: auto auto'><p style='min-width: 60px; padding: 0 10%'>ab</p><p id=t>abc</p></div>",
        "<div style='display: grid; grid-template-columns: auto auto'><p style='min-width: 60px; box-sizing: border-box; padding: 0 10%'>ab</p><p id=t>abc</p></div>",
        "<div style='display: grid; grid-template-columns: minmax(auto, 20px) auto'><p style='min-width: 60px; box-sizing: border-box; padding: 0 10%'>ab</p><p id=t>abc</p></div>",
        "<div style='display: flex'><p style='flex: 0 0 60px; padding: 0 10%'>ab</p><p id=t>abc</p></div>",
        "<div style='display: flex'><p style='flex: 0 0 60px; box-sizing: border-box; padding: 0 10%'>ab</p><p id=t>abc</p></div>",
    ])
    func items(html: String) throws {
        try Self.expectNoRoom(html)
    }

    @Test func anInputMovedIntoAButton() throws {
        let inputs: [String] = ["<input id=i style='padding: 0 10%'>", "<input id=i style='padding: 0'>"]
        let pages: [BoxPage] = inputs.map({ BoxPage("\($0)<div id=f style='float: left'><button id=u>abc</button></div>", "") })
        for page: BoxPage in pages { page.page.apply([.move("i", into: "u")]) }
        try Self.expectSameWidth(pages[0], pages[1], sourceLocation: #_sourceLocation)
    }

    // MARK: - Helpers

    private static func expectNoRoom(_ html: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        for room: String in ["400px", "10px"] {
            let page: BoxPage = fitted(html, room: room)
            let plain: BoxPage = fitted(html.replacingOccurrences(of: "0 [0-9]+%", with: "0 0", options: .regularExpression), room: room)
            try expectSameWidth(page, plain, sourceLocation: sourceLocation)
            for text: String in ["abcde", "abcd"] {
                page.page.apply([.text(text, in: "t")])
                plain.page.apply([.text(text, in: "t")])
                try expectSameWidth(page, plain, sourceLocation: sourceLocation)
            }
            page.expectSettled(sourceLocation: sourceLocation)
        }
    }

    private static func fitted(_ html: String, room: String) -> BoxPage {
        return BoxPage("<div style='width: \(room)'><div id=f style='float: left'>\(html)</div></div>", "b, i { display: inline; }")
    }

    private static func expectSameWidth(_ page: BoxPage, _ plain: BoxPage, sourceLocation: SourceLocation) throws {
        let width: CGFloat = try page.place("f")[2]
        let expected: CGFloat = try plain.place("f")[2]
        #expect(abs(width - expected) < 0.01, "\(width) instead of \(expected)", sourceLocation: sourceLocation)
    }
}
