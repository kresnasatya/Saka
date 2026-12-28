import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AbsoluteCenteringTests {
    private func page(_ html: String, _ css: String) -> BoxPage {
        return BoxPage(html, "#c { position: relative; width: 300px; height: 200px; } #x { position: absolute; \(css) }")
    }

    // CSS 2.1 §10.3.7 and §10.6.4
    @Test(arguments: [
        ("left: 0; right: 0; margin: 0 auto", [125, 0, 50, 20]), ("inset: 0; margin: auto", [125, 90, 50, 20]), ("inset: 0; margin-left: auto", [250, 0, 50, 20]), ("inset: 0; margin-top: auto", [0, 180, 50, 20]), ("inset: 0; margin: 0 auto 0 10px", [10, 0, 50, 20]), ("inset: 10px 0 30px 40px; margin: auto", [145, 80, 50, 20]),
        ("inset: 0; margin: auto; padding: 5px; border: 1px solid red", [119, 84, 62, 32]), ("inset: 0; margin: auto; zoom: 2", [100, 80, 100, 40]), ("inset: 0; width: 500px; margin: 0 auto", [0, 0, 500, 20]), ("inset: 0; height: 300px; margin: auto 0", [0, -50, 50, 300]), ("inset: 0; width: 310px; margin-left: auto", [-10, 0, 310, 20]),
        ("right: 0; margin: auto", [250, 0, 50, 20]), ("left: 0; margin: auto", [0, 0, 50, 20]), ("inset: 0; width: auto; margin: 0 auto", [0, 0, 300, 20]), ("inset: 0; height: auto; margin: auto 0", [0, 0, 50, 200]),
    ] as [(String, [CGFloat])])
    func anAutoMarginTakesWhatIsLeft(css: String, expected: [CGFloat]) throws {
        let page: BoxPage = page("<div id=x></div>", "width: 50px; height: 20px; \(css)")
        #expect(try page.place() == expected)
        page.expectSettled()
    }

    // CSS 2.1 §10.4 and §10.7: the place is found again with the limit as the size.
    @Test(arguments: [
        ("inset: 0; width: auto; max-width: 100px; margin: auto", [100, 90, 100, 20]), ("inset: 0; height: auto; max-height: 100px; margin: auto", [125, 50, 50, 100]), ("right: 0; width: 200px; max-width: 100px", [200, 0, 100, 20]), ("left: 10px; width: auto; min-width: 60%", [10, 0, 180, 20]), ("bottom: 0; height: auto; min-height: 50px", [0, 150, 50, 50]),
        ("bottom: 0; height: auto; min-height: 25%", [0, 150, 50, 50]), ("top: 0; height: 100%; max-height: 50%", [0, 0, 50, 100]), ("inset: 0; width: auto; height: auto; max-width: 50px; min-width: 60px", [0, 0, 60, 200]), ("right: 0; max-width: 40px; padding: 5px; box-sizing: border-box", [260, 0, 40, 20]),
    ] as [(String, [CGFloat])])
    func theSizeStaysWithinItsLimits(css: String, expected: [CGFloat]) throws {
        let page: BoxPage = page("<div id=x></div>", "width: 50px; height: 20px; \(css)")
        #expect(try page.place() == expected)
        page.expectSettled()
    }

    // CSS 2.1 §10.3.8 and §10.6.5
    @Test(arguments: ["<img id=x width=40 height=80>", "<iframe id=x width=40 height=80></iframe>", "<canvas id=x width=40 height=80></canvas>", "<input id=x style=\"width: 40px; height: 80px\">"])
    func aReplacedElementIsInTheMiddle(html: String) throws {
        let page: BoxPage = page(html, "inset: 0; margin: auto; border: 0; padding: 0")
        #expect(try page.place() == [130, 60, 40, 80])
        page.expectSettled()
        try page.set("c", "height", "300px")
        #expect(try page.place() == [130, 110, 40, 80])
        page.expectSettled()
    }

    @Test func aButtonIsInTheMiddle() throws {
        let page: BoxPage = page("<button id=x>word</button>", "inset: 0; margin: auto; border: 0; padding: 0")
        let found: [CGFloat] = try page.place()
        #expect(abs(found[0] - (300 - found[2]) / 2) < 0.01)
        #expect(abs(found[1] - (200 - found[3]) / 2) < 0.01)
    }

    @Test(arguments: [("x", "margin", ["0", "auto", "auto 0"]), ("x", "max-width", ["10px", "none"]), ("x", "min-height", ["90%", "0"]), ("x", "width", ["90px", "auto"]), ("c", "width", ["200px"]), ("c", "height", ["100px", "auto"]), ("x", "left", ["auto", "0"]), ("x", "position", ["static", "absolute"])])
    func aChangeCanBeTakenBack(id: String, property: String, values: [String]) throws {
        let page: BoxPage = page("<p>above</p><div id=x>some words</div>", "inset: 0; margin: auto; width: 50px; height: 20px")
        for value: String in values {
            try page.set(id, property, value)
            page.expectSettled()
        }
    }
}
