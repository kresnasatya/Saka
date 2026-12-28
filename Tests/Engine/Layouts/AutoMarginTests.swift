import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AutoMarginTests {
    // CSS 2.1 §10.3.3: two auto margins share what is left, and are 0 when nothing is.
    @Test(arguments: [
        ("width: 100px; margin: 0 auto", 150, 100), ("max-width: 100px; margin: 0 auto", 150, 100), ("width: 100px; margin-left: auto", 300, 100), ("width: 100px; margin-right: auto", 0, 100), ("width: 100px; margin: 0 20px 0 auto", 280, 100), ("width: 100px; margin: 0 auto 0 20px", 20, 100),
        ("width: 50%; margin: 0 auto", 100, 200), ("width: 100px; padding: 0 9px; border: 1px solid red; margin: 0 auto", 140, 120), ("width: 500px; margin: 0 auto", 0, 500), ("width: 390px; margin: 0 20px 0 auto", 0, 390), ("margin: 0 auto", 0, 400), ("min-width: 500px; margin: 0 auto", 0, 500),
        ("width: 100px; margin: 0 AUTO", 150, 100), ("width: 100px; zoom: 2; margin: 0 auto", 100, 200), ("width: 100px; margin: 0 auto; float: left", 0, 100), ("width: 100px; margin: 0 auto; float: right", 300, 100), ("width: 100px; margin: 0 auto; display: grid", 150, 100),
    ] as [(String, CGFloat, CGFloat)])
    func aBlockIsMovedToTheMiddle(css: String, left: CGFloat, width: CGFloat) throws {
        let page: BoxPage = BoxPage("<div id=x><div id=k></div></div>", "#x { \(css) }")
        let found: [CGFloat] = try page.place()
        #expect([found[0], found[2]] == [left, width])
        page.expectSettled()
    }

    // CSS 2.1 §10.6.3: above and below, an auto margin of a block is 0.
    @Test func aboveAndBelowItIsNothing() throws {
        let page: BoxPage = BoxPage("<p id=a>a</p><div id=x><div id=k></div></div><p id=n>n</p>", "#x { margin: auto; } #c { height: 300px; }")
        #expect(try page.place()[1] == page.place("a")[3])
        #expect(try page.place("n")[1] == page.place()[1] + 50)
    }

    @Test func theContentsMoveAlong() throws {
        let page: BoxPage = BoxPage("<div id=x><p id=t>word</p>loose<div id=in></div></div>", "#x { width: 200px; margin: 0 auto; } #in { width: 50px; margin: 0 auto; }")
        let left: CGFloat = page.page.tree.x(try page.box("c")) + 100
        #expect(page.page.textPoint("word", offset: 0).x == left)
        #expect(page.page.textPoint("loose", offset: 0).x == left)
        #expect(try page.place("in")[0] == 175)
        try page.set("c", "width", "300px")
        #expect(page.page.textPoint("word", offset: 0).x == left - 50)
        page.expectSettled()
    }

    // CSS 2.1 §10.3.4: a block-level replaced element keeps its own width.
    @Test(arguments: [
        "<img id=x width=60 height=40>", "<canvas id=x width=60 height=40></canvas>", "<iframe id=x width=60 height=40></iframe>", "<input id=x style=\"width: 60px\">", "<button id=x>word</button>", "<img id=x style=\"width: 15%; height: 9px\">", "<img id=x style=\"width: 99px; max-width: 60px; height: 9px\">",
    ])
    func aReplacedElementIsMovedToTheMiddle(html: String) throws {
        let page: BoxPage = BoxPage(html, "#x { display: block; padding: 0; border: 0; margin: 0 auto; }")
        let found: [CGFloat] = try page.place()
        #expect(abs(found[0] - (400 - found[2]) / 2) < 0.01)
        #expect(found[2] == 60 || html.contains("button"))
        page.expectSettled()
        try page.set("x", "margin", "0 7px 0 auto")
        #expect(try abs(page.place()[0] - (393 - found[2])) < 0.01)
        try page.set("x", "margin", "0")
        #expect(try page.place()[0] == 0)
        page.expectSettled()
    }

    // CSS 2.1 §9.5: beside a float, the room that is left counts.
    @Test func besideAFloatItIsInTheMiddleOfTheRest() throws {
        let page: BoxPage = BoxPage("<div id=f></div><div id=x><div id=k></div></div>", "#f { float: left; width: 100px; height: 60px; } #x { overflow: hidden; width: 100px; margin: 0 auto; }")
        #expect(try page.place() == [200, 0, 100, 50])
        try page.set("x", "width", "auto")
        #expect(try page.place() == [100, 0, 300, 50])
        try page.set("x", "max-width", "200px")
        #expect(try page.place() == [150, 0, 200, 50])
        page.expectSettled()
    }

    @Test func aWholePageIsCentred() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body id=b>text</body></html>", rules: "html, body { display: block; margin: 0; } body { max-width: 600px; margin: 0 auto; }")
        let tree: LayoutTree = page.tree
        let body: Rect = tree.selfRect(try #require(page.firstElement(id: "b")?.ref.layoutID))
        #expect(body.right - body.left == 600)
        #expect(body.left + body.right == 2 * tree.x(tree.rootID) + tree.width(tree.rootID))
    }
}
