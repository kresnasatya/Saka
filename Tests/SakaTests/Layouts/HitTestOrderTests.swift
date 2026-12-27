import Foundation
import Testing

@testable import Engine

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
        var node: NodeID? = page.tree.hitTest(page.tree.rootID, x: origin.left + x, y: origin.top + y)?.dom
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

    @Test func scrollingMovesTheContentsButNotTheBox() throws {
        let page: LayoutTestPage = page(
            #"<div id="box"><div id="one"></div><div id="two"></div><div id="three"></div></div>"#,
            "#box { overflow: scroll; height: 100px; } #box div { width: 50px; height: 80px; } #box #three { height: 400px; }"
        )
        #expect(try hit(page, 10, 90) == "two")
        #expect(try hit(page, 10, 150) == "body")

        let box: ElementRef = try #require(page.firstElement(id: "box"))
        page.tree.dom.side.scrollOffsets[box.id] = 60
        #expect(try hit(page, 10, 10) == "one")
        #expect(try hit(page, 10, 30) == "two")
        page.tree.dom.side.scrollOffsets[box.id] = 300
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
        page.tree.dom.side.scrollOffsets[box.id] = 40
        #expect(try hit(page, 210, 100) == "one")
        #expect(try hit(page, 210, 120) == "two")
        #expect(try hit(page, 10, 20) == "body")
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
            hit = tree.hitTest(tree.rootID, x: rect.left + 5, y: rect.top + 5)
        })
        #expect(hit?.dom == target.id)
    }
}
