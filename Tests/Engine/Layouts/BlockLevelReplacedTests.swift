import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct BlockLevelReplacedTests {
    nonisolated private static let elements: [String] = [
        #"<img id="x" width="60" height="40">"#, #"<canvas id="x" width="60" height="40"></canvas>"#, #"<iframe id="x" width="60" height="40"></iframe>"#, #"<button id="x">word</button>"#, #"<input id="x" type="checkbox">"#,
    ]

    private func page(_ html: String, _ css: String) -> LayoutTestPage {
        return LayoutTestPage(
            html: #"<html><body><div id="d">\#(html)</div></body></html>"#,
            rules: "html { width: 600px; } html, body, div { display: block; margin: 0; padding: 0; } #x { \(css) }"
        )
    }

    private func rect(_ page: LayoutTestPage, _ id: String) throws -> Rect {
        return page.tree.selfRect(try #require(page.firstElement(id: id)?.ref.layoutID))
    }

    private func size(_ page: LayoutTestPage) throws -> Size {
        let found: Rect = try rect(page, "x")
        return Size(width: found.right - found.left, height: found.bottom - found.top)
    }

    // CSS 2.1 §10.3.4, §10.3.6 and §10.3.8: the width is found as for an inline replaced element.
    @Test(arguments: elements)
    func paddingBorderAndZoomCountOnce(html: String) throws {
        let edges: String = "padding: 4px; border: 3px solid red; zoom: 2;"
        let inline: LayoutTestPage = page(html, edges)
        for css: String in ["display: block", "float: left", "position: absolute"] {
            let block: LayoutTestPage = page(html, "\(edges) \(css)")
            #expect(try size(block) == size(inline), "\(css)")
            let parent: Rect = try rect(block, "d")
            #expect(try rect(block, "x").left == parent.left, "\(css)")
            #expect(try rect(block, "x").top == parent.top, "\(css)")
        }
    }

    @Test(arguments: ["display: block", "float: left"])
    func marginsStayOutside(css: String) throws {
        let page: LayoutTestPage = page(Self.elements[0], "margin: 5px 6px 7px 8px; border: 3px solid red; \(css)")
        let parent: Rect = try rect(page, "d")
        #expect(try rect(page, "x").left == parent.left + 8)
        #expect(try rect(page, "x").top == parent.top + 5)
        #expect(try size(page) == Size(width: 66, height: 46))
    }

    @Test(arguments: [#"<button id="x">word</button>"#, #"<canvas id="x" width="60" height="10"></canvas>"#])
    func theStyleStillMakesRoomForAButtonAndACanvas(html: String) throws {
        for (css, height): (String, CGFloat) in [
            ("height: 58px; padding: 0 8px", 58), ("height: 58px; padding: 4px; border: 1px solid red", 68), ("height: 58px; padding: 4px; border: 1px solid red; box-sizing: border-box", 58),
        ] {
            let page: LayoutTestPage = page(html, "display: block; \(css)")
            let parent: Rect = try rect(page, "d")
            #expect(parent.bottom - parent.top == height, "\(css)")
        }
        let float: LayoutTestPage = page(#"<div id="f" style="float: left">\#(html)</div>"#, "display: block; width: 150px; padding: 5px;")
        let box: Rect = try rect(float, "f")
        #expect(box.right - box.left == 160)
    }

    // CSS 2.1 §9.2.1.1: the anonymous block around a run of text and elements has no box properties of its own.
    @Test(arguments: [#"<button id="x">word</button>"#, #"<img id="x" width="60" height="40">"#, #"<b id="x">word</b>"#])
    func aRunDoesNotTakeTheBoxOfItsFirstElement(html: String) throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<html><body><div id="d">\#(html) text<p>below</p></div></body></html>"#,
            rules: "html, body, div, p { display: block; margin: 0; } #x { padding: 9px; height: 40px; position: relative; }"
        )
        let parent: LayoutID = try #require(page.firstElement(id: "d")?.ref.layoutID)
        let run: LayoutID = try #require(page.tree.childrenIDs(of: parent).first)
        let line: LayoutID = try #require(page.tree.childrenIDs(of: run).first)
        #expect(page.tree.y(run) == page.tree.y(parent))
        #expect(page.tree.height(run) == page.tree.height(line))
    }

    // CSS 2.1 §10.1: the percentage of an absolutely positioned box is of the nearest positioned box, or of the page.
    @Test(arguments: [
        ("display: block", 300), ("float: left", 300), ("position: absolute", 400), ("position: absolute; } #d { position: relative;", 300),
    ] as [(String, CGFloat)])
    func aPercentageIsTakenOnce(css: String, width: CGFloat) throws {
        for html: String in [#"<img id="x" width="50%" height="40">"#, #"<input id="x" style="width: 50%">"#] {
            #expect(try size(page(html, css)).width == width, "\(html)")
        }
    }

    @Test(arguments: elements)
    func effectsApplyOnce(html: String) throws {
        func effects(_ css: String) -> Int {
            let page: LayoutTestPage = page(html, "transform: translate(30px, 20px); opacity: 0.5; \(css)")
            page.frame.paint()
            return page.frame.displayList.filter({ (op: DisplayOp) -> Bool in
                if case .beginEffect = op { return true }
                return false
            }).count
        }
        let inline: Int = effects("")
        #expect(inline > 0)
        #expect(effects("display: block") == inline)
        #expect(effects("position: absolute") == inline)
    }

    @Test(arguments: elements)
    func aMovedBoxIsHitWhereItShows(html: String) throws {
        let page: LayoutTestPage = page(html, "display: block; transform: translate(100px, 70px);")
        let x: ElementRef = try #require(page.firstElement(id: "x"))
        let box: Rect = try rect(page, "x")
        func hits(_ dx: CGFloat, _ dy: CGFloat) -> Bool {
            var node: NodeID? = page.laidOut.hitTest(page.tree.rootID, x: box.left + 3 + dx, y: box.top + 3 + dy)?.dom
            while let current: NodeID = node, current != x.id { node = page.tree.inputs.parent(current) }
            return node != nil
        }
        #expect(hits(100, 70))
        #expect(!hits(0, 0))
        #expect(!hits(200, 140))
    }

    @Test func aBlockImageKeepsItsPlaceAmongPositionedSiblings() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<html><body><div id="d"><img id="x" width="60" height="40"><div id="over"></div></div></body></html>"#,
            rules: "html, body, div { display: block; } #x { display: block; position: relative; z-index: 2; } #over { height: 40px; transform: translate(0px, -40px); }"
        )
        let box: Rect = try rect(page, "x")
        #expect(page.laidOut.hitTest(page.tree.rootID, x: box.left + 5, y: box.top + 5)?.dom == page.firstElement(id: "x")?.id)
    }
}
