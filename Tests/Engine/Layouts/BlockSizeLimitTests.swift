import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct BlockSizeLimitTests {
    // MARK: - Widths

    // CSS 2.1 §10.2 and §10.4: the smallest width wins over the largest.
    @Test(arguments: [
        ("max-width: 100px", 100), ("max-width: 900px", 400), ("max-width: 25%", 100), ("max-width: calc(50% - 20px)", 180), ("max-width: 0", 0), ("min-width: 500px", 500), ("min-width: 10px", 400),
        ("min-width: 500px; max-width: 100px", 500), ("width: 50px; min-width: 50%", 200), ("width: 300px; max-width: 100px", 100), ("width: 50%", 200), ("width: 150%", 600), ("width: calc(100% - 50px)", 350), ("width: 50%; max-width: 25%", 100),
        ("max-width: 100px; padding: 0 10px; border: 1px solid red", 122), ("max-width: 100px; padding: 0 10px; box-sizing: border-box", 100), ("width: 50%; padding: 0 10px", 220), ("width: 50%; padding: 0 10px; box-sizing: border-box", 200),
        ("min-width: 5px; width: 0; padding: 0 10px; box-sizing: border-box", 20), ("zoom: 2; max-width: 100px", 200), ("zoom: 2; width: 50%", 200), ("max-width: 100px; margin-right: 390px", 10),
    ] as [(String, CGFloat)])
    func theWidthStaysWithinItsLimits(css: String, width: CGFloat) throws {
        let page: BoxPage = BoxPage("<div id=x><div id=k></div></div>", "#x { \(css) }")
        #expect(try page.place()[2] == width)
        page.expectSettled()
    }

    // CSS 2.1 §10.3.5
    @Test(arguments: [("width: 25%", 100), ("min-width: 300px", 300), ("width: 300px; max-width: 50%", 200), ("min-width: 150%; max-width: 10px", 600), ("max-width: 30px", 30)] as [(String, CGFloat)])
    func aFloatHasLimitsToo(css: String, width: CGFloat) throws {
        for html: String in ["<div id=x>w w w w w w w w w w w w w w w w</div>", "text <b id=x>w w w w w w w w w w w w w w w w</b> text"] {
            let page: BoxPage = BoxPage(html, "#x { float: left; font-size: 10px; \(css) }")
            #expect(try page.place()[2] == width, "\(html)")
            page.expectSettled()
        }
    }

    // CSS Sizing 3 §5.2: the limits of a box count in the box around it.
    @Test(arguments: [("max-width: 100px", 100), ("max-width: 100px; padding: 0 5px", 110), ("min-width: 300px", 300), ("width: 50px; min-width: 60px", 60), ("max-width: 1%; min-width: 390px", 390)] as [(String, CGFloat)])
    func aBoxAroundItFitsTheLimits(css: String, width: CGFloat) throws {
        let page: BoxPage = BoxPage("<div id=f><div id=y><div id=x>\(Array(repeating: "word", count: 9).joined(separator: " "))</div></div></div>", "#f { float: left; } #x { font-size: 10px; \(css) }")
        #expect(try page.place("f")[2] == width)
        #expect(try page.place("f")[2] >= page.place("x")[2])
        page.expectSettled()
    }

    @Test func textBreaksWithinTheLargestWidth() throws {
        let page: BoxPage = BoxPage("<p id=x>\(Array(repeating: "word", count: 20).joined(separator: " "))</p><p id=n>next</p>", "#x { max-width: 90px; }")
        let element: ElementRef = try #require(page.page.firstElement(id: "x"))
        #expect(page.page.lineIDs(in: element).count > 5)
        #expect(try page.place("n")[1] == page.place()[3])
    }

    // MARK: - Heights

    // CSS 2.1 §10.7: a percentage of a height that follows from the content counts as 0 or none.
    @Test(arguments: [
        ("min-height: 80px", 80), ("min-height: 20px", 50), ("max-height: 20px", 20), ("max-height: 80px", 50), ("min-height: 80px; max-height: 20px", 80), ("height: 10px; min-height: 30px", 30), ("height: 300px; max-height: 60px", 60), ("max-height: 0", 0),
        ("max-height: 20px; padding: 5px 0", 30), ("max-height: 20px; padding: 5px 0; box-sizing: border-box", 20), ("min-height: 80px; border: 1px solid red; box-sizing: border-box", 80), ("min-height: 90%", 50), ("max-height: 10%", 50), ("zoom: 2; min-height: 80px", 160), ("min-height: 50vh", 300),
    ] as [(String, CGFloat)])
    func theHeightStaysWithinItsLimits(css: String, height: CGFloat) throws {
        for html: String in ["<div id=x><div id=k></div></div>", "<div id=x style=\"display: grid\"><div id=k></div></div>"] {
            let page: BoxPage = BoxPage("\(html)<p id=n>next</p>", "#x { \(css) }")
            #expect(try page.place()[3] == height, "\(html)")
            #expect(try page.place("n")[1] == height, "\(html)")
            page.expectSettled()
        }
    }

    @Test func aLineOfTextGrowsAndScrolls() throws {
        let tall: BoxPage = BoxPage("<p id=x>text</p>", "#x { min-height: 70px; }")
        #expect(try tall.place()[3] == 70)
        let short: BoxPage = BoxPage("<p id=x>text</p>", "#x { max-height: 5px; overflow: scroll; }")
        #expect(try short.place()[3] == 5)
        #expect(try short.page.tree.blockScrollRange(short.box("x")) > 5)
        tall.expectSettled()
        short.expectSettled()
    }

    // MARK: - Changes

    @Test(arguments: [
        ("x", "max-width", ["90px", "50%", "none"]), ("x", "min-width", ["450px", "0", "auto"]), ("x", "max-height", ["10px", "none"]), ("x", "min-height", ["120px", "auto"]), ("x", "width", ["50%", "auto"]), ("x", "margin", ["0 auto", "0"]), ("x", "margin-left", ["auto", "3px"]),
        ("c", "width", ["300px", "700px"]), ("y", "max-width", ["50px", "none"]), ("y", "min-height", ["70px", "0"]), ("f", "min-width", ["200px", "50%"]), ("f", "max-width", ["20px", "none"]), ("i", "margin", ["0 auto", "0"]), ("i", "max-width", ["10px", "none"]), ("i", "min-height", ["90px", "auto"]), ("i", "max-height", ["9px", "none"]),
        ("j", "max-height", ["9px", "none"]), ("j", "min-width", ["99px", "auto"]), ("q", "min-width", ["99px", "auto"]), ("q", "max-height", ["9px", "none"]),
    ])
    func aChangeCanBeTakenBack(id: String, property: String, values: [String]) throws {
        let page: BoxPage = Self.mixedPage()
        for value: String in values {
            try page.set(id, property, value)
            page.expectSettled()
        }
    }

    @Test func theWindowGetsNarrowerAndWider() throws {
        let page: BoxPage = Self.mixedPage()
        try page.set("x", "margin", "0 auto")
        for id: String in ["c", "y"] { try page.set(id, "width", "50%") }
        for width: CGFloat in [300, 90, 1000] {
            page.page.frame.setViewport(width: width, height: 600)
            page.page.frame.setNeedsViewportResize()
            page.page.frame.render()
            page.expectSettled()
        }
    }

    @Test func manyRandomChanges() throws {
        let page: BoxPage = BoxPage(
            "<div id=x>some text to break here<div id=y><div id=k></div>loose</div></div><div id=g><p id=h>one</p><p id=t>two</p><img id=i width=60 height=40></div><p>end</p>",
            "#i { display: block; } #g { display: grid; grid-template-columns: 1fr auto; }"
        )
        var seed: UInt64 = 11
        func random(_ count: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(count))
        }
        let ids: [String] = ["c", "x", "y", "g", "h", "t", "i", "k"]
        let changes: [(String, [String])] = [
            ("width", ["auto", "70px", "50%", "120%"]), ("height", ["auto", "10px", "70px"]), ("min-width", ["auto", "0", "90px", "60%"]), ("max-width", ["none", "40px", "80%"]), ("min-height", ["auto", "35px", "50%"]), ("max-height", ["none", "15px", "50%"]),
            ("margin-left", ["auto", "auto", "5px"]), ("margin-right", ["auto", "auto", "0"]), ("margin-top", ["auto", "4px"]), ("margin-bottom", ["auto", "0"]), ("box-sizing", ["content-box", "border-box"]), ("padding", ["0", "6px"]),
        ]
        for _ in 0..<250 {
            let change: (String, [String]) = changes[random(changes.count)]
            try page.set(ids[random(ids.count)], change.0, change.1[random(change.1.count)])
            page.expectSettled()
        }
    }

    private static func mixedPage() -> BoxPage {
        return BoxPage(
            "<div id=f>float me</div><div id=x>some text to break here<div id=y><div id=k></div>loose</div><img id=i width=60 height=40></div><div id=g><p id=h>one</p><p>two</p></div><p>a <img id=j width=30 height=20> <input id=q> b</p>",
            "#f { float: left; } #i { display: block; } #g { display: grid; grid-template-columns: 1fr auto; }"
        )
    }
}
