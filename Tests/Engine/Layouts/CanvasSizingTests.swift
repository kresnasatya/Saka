import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.12.5: the natural size of a canvas is the size of its bitmap.
@Suite(.serialized)
@MainActor
struct CanvasSizingTests {
    private static let rules: String = "html { width: 400px; } body, p, div { display: block; }"

    private func page(_ attributes: String, _ css: String, around: String = "") -> LayoutTestPage {
        return LayoutTestPage(html: "<div id=\"d\"><canvas id=\"c\" \(attributes)></canvas></div>", rules: "\(Self.rules) #d { \(around) } #c { \(css) }")
    }

    private func size(_ page: LayoutTestPage) throws -> Size {
        let canvas: ElementRef = try #require(page.firstElement(id: "c"))
        let id: LayoutID = try #require(page.firstEmbedID(in: canvas))
        return Size(width: page.tree.width(id), height: page.tree.height(id))
    }

    // MARK: - CSS sizes

    // CSS 2.1 §10.3.2, §10.4 and §10.6.2
    @Test(arguments: [
        ("", 200, 100), ("width: 50px", 50, 25), ("height: 50px", 100, 50), ("width: 60px; height: 60px", 60, 60), ("width: 25%", 100, 50), ("width: 100%", 400, 200),
        ("max-width: 100px", 100, 50), ("max-height: 50px", 100, 50), ("min-width: 300px", 300, 150), ("width: 300px; max-width: 100px", 100, 50), ("width: 60px; aspect-ratio: 1 / 1", 60, 60),
        ("width: 100px; box-sizing: border-box; padding: 10px", 80, 40), ("width: 100px; padding: 10px", 100, 50), ("box-sizing: border-box; padding: 10px", 200, 100),
    ] as [(String, CGFloat, CGFloat)])
    func cssSizesACanvas(css: String, width: CGFloat, height: CGFloat) throws {
        for display: String in ["inline", "block"] {
            let page: LayoutTestPage = page("width=200 height=100", "display: \(display); \(css)")
            #expect(try size(page) == Size(width: width, height: height), "\(display)")
            expectIncrementalMatchesFull(page)
        }
    }

    @Test(arguments: [
        ("", "", 300, 150), ("", "width: 100px", 100, 50), ("width=1000 height=500", "max-width: 100%; height: auto", 400, 200),
        ("width=0 height=40", "", 0, 40), ("width=0 height=40", "width: 50px", 50, 40), ("width=40 height=0", "height: 50px", 40, 50),
    ] as [(String, String, CGFloat, CGFloat)])
    func theAttributesGiveTheNaturalSize(attributes: String, css: String, width: CGFloat, height: CGFloat) throws {
        #expect(try size(page(attributes, css)) == Size(width: width, height: height))
    }

    // MARK: - In other boxes

    @Test(arguments: [
        ("float: left", "", 100), ("display: flex", "", 400), ("display: grid", "", 400), ("position: absolute", "", 100), ("position: relative; height: 90px", "position: absolute; left: 0", 400),
    ] as [(String, String, CGFloat)])
    func theBoxAroundItUsesTheCSSSize(around: String, css: String, outer: CGFloat) throws {
        let page: LayoutTestPage = page("width=200 height=100", "width: 100px; height: 50px; \(css)", around: around)
        #expect(try size(page) == Size(width: 100, height: 50))
        let box: LayoutID = try #require(page.firstElement(id: "d")?.ref.layoutID)
        #expect(page.tree.width(box) == outer)
        expectIncrementalMatchesFull(page)
    }

    // MARK: - Changes

    @Test(arguments: [("width", "60px", 60, 30), ("height", "20px", 40, 20), ("width", "10%", 40, 20), ("maxWidth", "100px", 100, 50)] as [(String, String, CGFloat, CGFloat)])
    func aStyleChangeIsFollowed(property: String, value: String, width: CGFloat, height: CGFloat) throws {
        let page: LayoutTestPage = page("width=200 height=100", "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "change", code: "document.getElementById('c').style.\(property) = '\(value)';")
        page.frame.render()
        #expect(try size(page) == Size(width: width, height: height))
        expectIncrementalMatchesFull(page)
    }

    @Test func aPercentageFollowsTheViewport() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p><canvas id=\"c\" width=\"200\" height=\"100\"></canvas></p>", rules: "body, p { display: block; } canvas { width: 50%; }")
        let before: Size = try size(page)
        page.frame.setViewport(width: 400, height: 600)
        page.frame.setNeedsViewportResize()
        page.frame.render()
        #expect(try size(page).width < before.width)
        expectIncrementalMatchesFull(page)
    }

    // MARK: - The bitmap

    @Test func theCSSSizeStretchesTheBitmapAndDoesNotChangeIt() throws {
        let page: LayoutTestPage = page("width=400 height=200", "width: 200px; height: 100px")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "draw", code: "var c = document.getElementById('c'), x = c.getContext('2d'); x.scale(2, 2); x.fillRect(0, 0, 200, 100); var r = c.getBoundingClientRect();")
        #expect(page.frame.js.evaluate("[r.width, r.height, c.width, c.height, x.getImageData(399, 199, 1, 1).data[3]].join()") == "200,100,400,200,255")

        page.frame.setNeedsPaint()
        page.frame.paint()
        let shown: [Rect] = page.frame.displayList.compactMap({ (op: DisplayOp) -> Rect? in
            if case .image(let image, _, let rect, _) = op, image.width == 400 { return rect }
            return nil
        })
        #expect(shown.map({ Size(width: $0.right - $0.left, height: $0.bottom - $0.top) }) == [Size(width: 200, height: 100)])
    }
}
