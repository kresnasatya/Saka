import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS 2.1 §8.4: a percentage is of the width of the containing block, also for an input in a button.
@Suite(.serialized)
@MainActor
struct ButtonPercentSpacingTests {
    private static let css: String = "b { display: inline; } button, input { border: 0; margin: 0; padding: 0; } input { width: 50px; }"

    @Test(arguments: [
        ("width: 200px", "padding: 10%", "20px"),
        ("width: 200px; padding: 0 30px", "padding: 10%", "20px"),
        ("width: 200px; zoom: 2", "padding: 10%", "20px"),
        ("width: 200px", "padding: calc(10% - 50px)", "0px"),
        ("width: 200px", "padding: calc(10% + 5px)", "25px"),
        ("width: 200px", "padding: 10%; position: absolute", "20px"),
        ("", "padding: 10%", "5px"),
        ("", "padding: 10%; width: 100px; box-sizing: border-box", "10px"),
        ("", "padding: 200%", "100px"),
    ])
    func theButtonDecides(button: String, input: String, padding: String) throws {
        let page: BoxPage = BoxPage("<button id=u style='\(button)'><input id=i style='\(input)'></button>", Self.css)
        for side: String in ["left", "top"] { #expect(page.page.style("padding-\(side)", of: "i") == padding) }
        page.expectSettled()
    }

    @Test func aPaddingMakesTheButtonHigherButNotWider() throws {
        let plain: [CGFloat] = try BoxPage("<button id=u><input id=i></button>", Self.css).place("u")
        let padded: [CGFloat] = try BoxPage("<button id=u><input id=i style='padding: 10%'></button>", Self.css).place("u")
        #expect(padded[2] == plain[2])
        #expect(abs(padded[3] - plain[3] - 10) < 0.01, "\(padded) after \(plain)")
    }

    @Test(arguments: [
        ("<input id=i style='padding: 10%'><button id=u style='width: 200px'>abc</button>", [.move("i", into: "u")], "20px"),
        ("<button id=u style='width: 200px'>abc</button><input id=i style='padding: 10%'>", [.move("i", into: "u")], "20px"),
        ("<input id=i style='padding: 10%'><button style='width: 200px'>abc <b id=u>d</b></button>", [.move("i", into: "u")], "20px"),
        ("<p id=u></p><button style='width: 200px'>abc <input id=i style='padding: 10%'></button>", [.move("i", into: "u")], "40px"),
    ] as [(String, [PageEdit], String)])
    func anInputThatMovesFollowsItsNewPlace(html: String, edits: [PageEdit], padding: String) throws {
        let page: BoxPage = BoxPage(html, Self.css)
        page.page.apply(edits)
        #expect(page.page.style("padding-left", of: "i") == padding)
        page.expectSettled()
    }

    @Test(arguments: [
        ("u", "width", ["100px", "50%", "auto"]), ("c", "width", ["200px", "600px"]), ("u", "zoom", ["2", "1"]), ("u", "display", ["block", "none", "inline-block"]), ("u", "position", ["absolute", "static"]),
        ("i", "padding", ["0", "20%", "3px", "5% 10%"]), ("i", "width", ["80px", "20px"]), ("i", "box-sizing", ["border-box", "content-box"]), ("i", "zoom", ["2", "1"]),
    ])
    func aChangeGivesTheSameAsANewLayout(id: String, property: String, values: [String]) throws {
        for width: String in ["auto", "50%"] {
            let page: BoxPage = BoxPage("<p>one <button id=u style='width: \(width)'>two <input id=i style='padding: 10%'> three</button> four</p>", Self.css)
            page.expectSettled()
            for value: String in values {
                try page.set(id, property, value)
                page.expectSettled()
            }
        }
    }

    @Test(arguments: ["display: flex", "display: grid", "width: 90px"])
    func otherLayoutsAroundTheButton(box: String) throws {
        let page: BoxPage = BoxPage("<div id=x style='\(box)'><button id=u style='padding: 5%'>two <input id=i style='padding: 10%'></button></div>", Self.css)
        page.expectSettled()
        for width: String in ["150px", "300px"] {
            try page.set("x", "width", width)
            page.expectSettled()
        }
    }
}
