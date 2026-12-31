import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct HitTestOrderTests {
    private static let rules: String = """
        html { width: 600px; }
        html, body, div, p { display: block; margin: 0; padding: 0; }
        body { height: 600px; }
        """

    private func page(_ html: String, _ rules: String) -> LayoutTestPage {
        return LayoutTestPage(html: "<html><body id=\"body\">\(html)</body></html>", rules: Self.rules + rules)
    }

    private func hit(_ page: LayoutTestPage, _ x: CGFloat, _ y: CGFloat, from id: String = "body") throws -> String? {
        let start: ElementRef = try #require(page.firstElement(id: id))
        let origin: Rect = page.tree.selfRect(try #require(start.ref.layoutID))
        var node: NodeID? = page.laidOut.hitTest(page.tree.rootID, x: origin.left + x, y: origin.top + y)?.dom
        while let current: NodeID = node {
            if let name: String = page.tree.inputs.attributes(current)["id"] { return name }
            node = page.tree.inputs.parent(current)
        }
        return nil
    }

    @Test func aChildIsHitBeforeItsParent() throws {
        let page: LayoutTestPage = page(
            #"<div id="outer"><div id="inner"></div></div>"#,
            "#outer { height: 100px; } #inner { height: 40px; }"
        )
        #expect(try hit(page, 10, 20) == "inner")
        #expect(try hit(page, 10, 80) == "outer")
        #expect(try hit(page, 10, 200) == "body")
    }

    // CSS 2.1 §9.2.1.1: an anonymous block takes its properties from the block around it. Saka also hits that block.
    @Test(arguments: [
        (#"<div id="outer"><input id="first" type="checkbox"><div id="block"></div></div>"#, "#block { height: 40px; }"),
        (#"<div id="outer"><b id="first">word</b> more<div id="block"></div></div>"#, "#block { height: 40px; }"),
        (#"<div id="outer"><input id="first" type="checkbox"></div>"#, "#outer { display: grid; }"),
        (#"<div id="outer"><input id="first" type="checkbox"></div>"#, "#first { display: block; }"),
        (#"<div id="outer"><button id="first">word</button></div>"#, "#first { display: block; }"),
    ])
    func emptySpaceBesideInlineContentBelongsToTheBlock(html: String, rules: String) throws {
        let page: LayoutTestPage = page(html, rules)
        #expect(try hit(page, 5, 8) == "first")
        #expect(try hit(page, 300, 8) == "outer")
    }

    @Test func anEmptyBlockButtonIsHit() throws {
        let page: LayoutTestPage = page(#"<div id="outer"><button id="first"></button></div>"#, "#first { display: block; height: 30px; }")
        #expect(try hit(page, 5, 8) == "first")
    }

    @Test func anAnonymousBoxFollowsThePointerEventsOfItsBlock() throws {
        let page: LayoutTestPage = page(
            #"<div id="outer"><input id="first" type="checkbox"><div id="block"></div></div>"#,
            "#block { height: 40px; } #outer { pointer-events: none; } #first { pointer-events: auto; }"
        )
        #expect(try hit(page, 5, 8) == "first")
        #expect(try hit(page, 300, 8) == "body")
    }

    @Test(arguments: [("", "b"), ("#a { position: relative; z-index: 1; }", "a")])
    func theBoxOnTopIsHit(extra: String, expected: String) throws {
        let page: LayoutTestPage = page(
            #"<div id="a"><div></div></div><div id="b"></div>"#,
            "#a, #a div, #b { height: 100px; width: 100px; } #b { transform: translate(0px, -50px); } " + extra
        )
        #expect(try hit(page, 50, 75) == expected)
        #expect(try hit(page, 50, 25) == "a")
        #expect(try hit(page, 50, 125) == "b")
    }

    // CSS 2.1 Appendix E.2: a positioned box is above its siblings in the flow, before or after it.
    // CSS Transforms 1 §2 and CSS Color 3 §3.2: so is a box with a transform or an opacity below 1.
    @Test(arguments: [
        ("", "a"), ("#a { z-index: 0; }", "a"), ("#a { z-index: -1; }", "b"), ("#a { position: static; }", "b"), ("#b { position: relative; }", "b"), ("#b { position: relative; } #a { z-index: 1; }", "a"),
        ("#a { position: static; transform: translate(0px, 0px); }", "a"), ("#a { position: static; opacity: 0.5; }", "a"), ("#a { position: static; opacity: 0.5; z-index: -1; }", "a"), ("#b { transform: translate(0px, 0px); }", "b"), ("#b { opacity: 0.5; }", "b"),
    ])
    func aPositionedBoxIsAboveTheFlow(extra: String, expected: String) throws {
        let page: LayoutTestPage = page(
            #"<div id="a"></div><div id="b"></div>"#,
            "#a, #b { height: 100px; width: 100px; } #a { position: relative; background-color: red; } #b { margin-top: -50px; background-color: blue; } " + extra
        )
        #expect(try hit(page, 50, 75) == expected)
        page.frame.paint()
        let colors: [BrowserColor] = page.frame.displayList.compactMap({ (op: DisplayOp) -> BrowserColor? in
            guard case .rect(_, let color) = op else { return nil }
            return color
        })
        #expect(colors.last == BrowserColor(cssName: expected == "a" ? "red" : "blue"))
    }

    @Test func scrollingMovesTheContentsButNotTheBox() throws {
        let page: LayoutTestPage = page(
            #"<div id="box"><div id="one"></div><div id="two"></div><div id="three"></div></div>"#,
            "#box { overflow: scroll; height: 100px; } #box div { width: 50px; height: 80px; } #box #three { height: 400px; }"
        )
        #expect(try hit(page, 10, 90) == "two")
        #expect(try hit(page, 10, 150) == "body")

        let box: ElementRef = try #require(page.firstElement(id: "box"))
        page.frame.dom.side.scrollOffsets[box.id] = 60
        #expect(try hit(page, 10, 10) == "one")
        #expect(try hit(page, 10, 30) == "two")
        page.frame.dom.side.scrollOffsets[box.id] = 300
        #expect(try hit(page, 10, 50) == "three")
        #expect(try hit(page, 150, 50) == "box")
        #expect(try hit(page, 10, 150) == "body")
    }

    @Test func aScrolledBoxInsideATransformedOneIsHitWhereItShows() throws {
        let page: LayoutTestPage = page(
            #"<div id="moved"><div id="box"><div id="one"></div><div id="two"></div></div></div>"#,
            """
            #moved { width: 100px; transform: translate(200px, 50px); }
            #box { overflow: scroll; height: 100px; } #one, #two { height: 100px; }
            """
        )
        let box: ElementRef = try #require(page.firstElement(id: "box"))
        page.frame.dom.side.scrollOffsets[box.id] = 40
        #expect(try hit(page, 210, 100) == "one")
        #expect(try hit(page, 210, 120) == "two")
        #expect(try hit(page, 10, 20) == "body")
    }

    @Test(arguments: [
        (#"<p class="moved">word</p>"#, 1), (#"<div class="moved"><p>word</p></div>"#, 1), (#"<div class="moved"><p class="moved">word</p></div>"#, 2),
        (#"<div class="moved">word<p>block</p></div>"#, 1), (#"<p><button class="moved">word</button></p>"#, 1),
    ])
    func textInATransformedBoxIsHitWhereItShows(html: String, moves: Int) throws {
        let still: LayoutTestPage = page(html, "")
        let moved: LayoutTestPage = page(html, ".moved { transform: translate(150px, 100px); }")
        let word: Point = still.textPoint("word", offset: 1)
        let expected: NodeID = try #require(still.laidOut.hitTest(still.tree.rootID, x: word.x, y: word.y)).dom
        try #require(still.tree.inputs.text(expected) != nil)

        let shown: Point = Point(x: word.x + 150 * CGFloat(moves), y: word.y + 100 * CGFloat(moves))
        #expect(moved.laidOut.hitTest(moved.tree.rootID, x: shown.x, y: shown.y)?.dom == expected)
        #expect(moved.laidOut.hitTest(moved.tree.rootID, x: word.x, y: word.y)?.dom != expected)
    }

    // CSS Transforms 1 §2: transforms apply to transformable elements, and an inline box that is
    // not replaced is not one of them.
    @Test func aTransformDoesNotMoveAnInlineElementBesideABlock() throws {
        let page: LayoutTestPage = page(
            #"<div><span id="s">word</span><p>block</p></div>"#,
            "#s { transform: translate(150px, 100px); }"
        )
        let word: Point = page.textPoint("word", offset: 1)
        let hit: LayoutHit = try #require(page.laidOut.hitTest(page.tree.rootID, x: word.x, y: word.y))
        #expect(page.tree.inputs.parent(hit.dom) == page.firstElement(id: "s")?.id)
    }

    @Test func aLinkInATransformedParagraphCanBeClicked() throws {
        let page: LayoutTestPage = page(
            #"<p id="p">see <a href="/there">link</a></p>"#,
            "#p { transform: translate(150px, 100px); }"
        )
        let link: Point = page.textPoint("link", offset: 1)
        #expect(page.laidOut.linkHref(page.tree.rootID, x: link.x + 150, y: link.y + 100) == "/there")
    }

    @Test func aBoxFiveThousandLevelsDownIsHit() async {
        await #expect(processExitsWith: .success) { try await Self.hitDeepBox(depth: 5000) }
    }

    private static func hitDeepBox(depth: Int) throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<div id=\"box\"><div id=\"target\"></div></div>",
            rules: rules + "#target { height: 20px; }"
        )
        let box: ElementRef = try #require(page.firstElement(id: "box"))
        let target: ElementRef = try #require(page.firstElement(id: "target"))
        let rect: Rect = page.tree.selfRect(try #require(target.ref.layoutID))
        var tree: LayoutTree = page.tree
        tree.nestContents(of: try #require(box.ref.layoutID), depth: depth)
        var hit: LayoutHit? = nil
        withStackUsed(mostOfTheStack, {
            hit = LaidOutDocument(dom: page.frame.dom, tree: tree).hitTest(tree.rootID, x: rect.left + 5, y: rect.top + 5)
        })
        #expect(hit?.dom == target.id)
    }
}
