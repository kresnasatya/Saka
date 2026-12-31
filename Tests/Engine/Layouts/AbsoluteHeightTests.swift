import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AbsoluteHeightTests {
    private static let rules: String = """
        html { width: 600px; }
        html, body, div, p { display: block; margin: 0; padding: 0; }
        #c { position: relative; width: 300px; height: 200px; }
        #x { position: absolute; width: 50px; height: 20px; }
        """

    private func page(_ html: String, _ rules: String) -> LayoutTestPage {
        return LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: Self.rules + rules)
    }

    private func rect(_ page: LayoutTestPage, _ id: String) throws -> Rect {
        return page.tree.selfRect(try #require(page.firstElement(id: id)?.ref.layoutID))
    }

    private func place(_ page: LayoutTestPage, _ id: String = "x", in container: String = "c") throws -> [CGFloat] {
        let box: Rect = try rect(page, id)
        let outer: Rect = try rect(page, container)
        return [box.left - outer.left, box.top - outer.top, box.right - box.left, box.bottom - box.top]
    }

    private func set(_ page: LayoutTestPage, _ id: String, _ property: String, _ value: String) throws {
        let element: ElementRef = try #require(page.firstElement(id: id))
        setInlineStyle(element, property: property, value: value)
        page.frame.setNeedsStyle(element.ref)
        page.frame.render()
    }

    // MARK: - Bottom and height

    // CSS 2.1 §10.6.4
    @Test(arguments: [
        ("bottom: 0", [0, 180, 50, 20]), ("bottom: 10%", [0, 160, 50, 20]), ("bottom: 0; right: 0", [250, 180, 50, 20]), ("bottom: -30px", [0, 210, 50, 20]),
        ("top: 10px; bottom: 30px", [0, 10, 50, 20]), ("top: 10px; bottom: 30px; height: auto", [0, 10, 50, 160]), ("inset: 0; width: auto; height: auto", [0, 0, 300, 200]), ("top: 150px; bottom: 100px; height: auto", [0, 150, 50, 0]),
        ("height: 50%", [0, 0, 50, 100]), ("top: 25%; height: 50%", [0, 50, 50, 100]), ("bottom: 0; height: calc(100% - 50px)", [0, 50, 50, 150]), ("height: 100%; padding: 10px; box-sizing: border-box", [0, 0, 50, 200]), ("height: 100%; padding: 10px", [0, 0, 70, 220]),
        ("bottom: 5px; margin: 1px 2px 3px 4px", [4, 172, 50, 20]), ("bottom: 0; padding: 1px 2px 3px 4px; border: 5px solid red", [0, 166, 66, 34]), ("top: 0; bottom: 0; height: auto; padding: 5px; border: 1px solid red; margin: 2px 0", [0, 2, 62, 196]),
        ("bottom: 0; zoom: 2", [0, 160, 100, 40]), ("bottom: 10px; height: 50%; zoom: 2", [0, 80, 100, 100]),
    ] as [(String, [CGFloat])])
    func theBoxIsPlaced(css: String, expected: [CGFloat]) throws {
        let page: LayoutTestPage = page(#"<div id="c"><div id="x"></div></div>"#, "#x { \(css) }")
        #expect(try place(page) == expected)
        expectAllLayoutFieldsClean(page.tree)
        expectIncrementalMatchesFull(page)
    }

    @Test func itsContentsStandOnTheBottomEdge() throws {
        let page: LayoutTestPage = page(#"<div id="c"><p>above</p><div id="x"><p id="p">one two</p><p id="q">three</p><b id="b">!</b></div></div>"#, "#x { bottom: 7px; width: auto; height: auto; } #b { position: absolute; bottom: 0; right: 0; }")
        let box: Rect = try rect(page, "x")
        #expect(try box.bottom == rect(page, "c").bottom - 7)
        #expect(try rect(page, "p").top == box.top)
        #expect(try rect(page, "q").bottom == box.bottom)
        #expect(try rect(page, "b").bottom == box.bottom)
        #expect(box.bottom - box.top > 20)
        #expect(page.textPoint("three", offset: 0).y >= box.top)
        expectIncrementalMatchesFull(page)
    }

    @Test func theContainerIsAsTallAsItsContents() throws {
        let page: LayoutTestPage = page(#"<div id="c"><div id="x"></div><p id="p">text</p><div id="t"></div></div>"#, "#c { height: auto; padding: 5px 0; } #t { height: 90px; } #x { bottom: 0; height: 100%; }")
        let outer: Rect = try rect(page, "c")
        #expect(try rect(page, "x") == Rect(left: outer.left, top: outer.top, right: outer.left + 50, bottom: outer.bottom))
        try set(page, "t", "height", "300px")
        #expect(try rect(page, "x").bottom == rect(page, "c").bottom)
        #expect(try place(page)[3] > 300)
        expectIncrementalMatchesFull(page)
    }

    // CSS 2.1 §10.5: a percentage of a height that follows from the content counts as auto.
    @Test func inTheFlowAPercentageIsStillAuto() throws {
        let page: LayoutTestPage = page(#"<div id="n"><div id="p">text</div></div>"#, "#p { height: 50%; } #n { height: auto; }")
        #expect(try rect(page, "p").bottom == rect(page, "n").bottom)
    }

    // MARK: - The page

    // CSS 2.1 §10.1: without a positioned box around it, the window counts.
    @Test(arguments: [("bottom: 0", 580, 600), ("top: 50%", 300, 320), ("top: 0; bottom: 0; height: auto", 0, 600), ("top: 0; height: 25%", 0, 150)] as [(String, CGFloat, CGFloat)])
    func theWindowCounts(css: String, top: CGFloat, bottom: CGFloat) throws {
        let page: LayoutTestPage = page(#"<p>above</p><div id="x"></div><div id="tall"></div>"#, "#tall { height: 2000px; } #x { \(css) }")
        let box: Rect = try rect(page, "x")
        #expect([box.top, box.bottom] == [top, bottom])
        page.frame.setViewport(width: 800, height: 300)
        page.frame.setNeedsViewportResize()
        page.frame.render()
        let small: LayoutTestPage = self.page(#"<p>above</p><div id="x"></div><div id="tall"></div>"#, "#tall { height: 2000px; } #x { \(css) }")
        #expect(try small.tree.selfRect(#require(small.firstElement(id: "x")?.ref.layoutID)) == box)
        #expect(try rect(page, "x").bottom == (css.contains("%") ? (css.contains("50%") ? 170 : 75) : 300))
        expectIncrementalMatchesFull(page)
    }

    // MARK: - Replaced elements

    // CSS 2.1 §10.6.5: a percentage counts, and top with bottom does not stretch it.
    @Test(arguments: [
        (#"<input id="x">"#, "inset: 0; width: 100%; height: 100%", [0, 0, 300, 200]), (#"<input id="x" type="checkbox">"#, "bottom: 0; right: 0; width: 24px; height: 24px", [276, 176, 24, 24]),
        (#"<input id="x">"#, "left: 0; bottom: 10px; width: 60px; height: 50%", [0, 90, 60, 100]), (#"<input id="x">"#, "left: 0; top: 0; bottom: 0; width: 60px; height: 30px", [0, 0, 60, 30]),
        (#"<iframe id="x"></iframe>"#, "inset: 0; width: 100%; height: 100%", [0, 0, 300, 200]), (#"<iframe id="x"></iframe>"#, "inset: 0", [0, 0, 300, 150]),
        (#"<img id="x" width="40" height="80">"#, "bottom: 0; right: 0", [260, 120, 40, 80]), (#"<img id="x" style="aspect-ratio: 1 / 2">"#, "left: 0; top: 0; height: 100%; width: auto", [0, 0, 100, 200]),
        (#"<img id="x">"#, "inset: 0; width: 100%; height: 100%", [0, 0, 300, 200]), (#"<canvas id="x" width="40" height="80"></canvas>"#, "bottom: 0; right: 0", [260, 120, 40, 80]),
        (#"<input id="x">"#, "inset: 0; width: 100%; height: 100%; padding: 6px; border: 2px solid red; box-sizing: border-box", [0, 0, 300, 200]),
    ] as [(String, String, [CGFloat])])
    func aReplacedElementIsPlaced(html: String, css: String, expected: [CGFloat]) throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<html><body><div id="c"><p>text \#(html)</p></div></body></html>"#,
            rules: Self.rules.replacingOccurrences(of: "#x { position: absolute; width: 50px; height: 20px; }", with: "#x { position: absolute; \(css) }")
        )
        #expect(try place(page) == expected)
        expectAllLayoutFieldsClean(page.tree)
        try set(page, "c", "height", "400px")
        expectAllLayoutFieldsClean(page.tree)
        expectIncrementalMatchesFull(page)
        if css.contains("height: 100%") { #expect(try place(page)[3] == 400) }
    }

    @Test func anInvisibleInputCoversItsLabel() throws {
        let page: LayoutTestPage = page(#"<label id="c"><input id="x" type="checkbox"><span>some text</span></label>"#, "#c { display: block; } #x { inset: 0; width: 100%; height: 100%; opacity: 0; }")
        let box: Rect = try rect(page, "x")
        for point: Point in [Point(x: box.left + 2, y: box.top + 2), Point(x: box.right - 2, y: box.bottom - 2)] {
            #expect(page.laidOut.hitTest(page.tree.rootID, x: point.x, y: point.y)?.dom == page.firstElement(id: "x")?.id)
        }
        #expect(try box == rect(page, "c"))
    }

    // MARK: - Transforms

    // CSS Transforms 1 §2: any value other than none makes the box a containing block.
    @Test func aTransformedBoxIsAContainer() throws {
        let page: LayoutTestPage = page(#"<p>above</p><div id="c"><div><div id="x"></div></div></div>"#, "#c { position: static; transform: translate(10px, 20px); } #x { right: 0; bottom: 0; }")
        #expect(try place(page) == [250, 180, 50, 20])
        try set(page, "c", "transform", "none")
        #expect(try rect(page, "x").bottom == 600)
        expectIncrementalMatchesFull(page)
        try set(page, "c", "transform", "translate(1px, 2px)")
        #expect(try place(page) == [250, 180, 50, 20])
        expectIncrementalMatchesFull(page)
    }
}
