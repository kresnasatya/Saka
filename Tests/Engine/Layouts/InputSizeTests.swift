import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct InputSizeTests {
    private static let rules: String = """
        html { width: 600px; }
        html, body, div, p { display: block; margin: 0; padding: 0; }
        """

    private func page(_ html: String, _ rules: String = "") -> LayoutTestPage {
        return LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: Self.rules + rules)
    }

    private func rect(_ page: LayoutTestPage, _ id: String = "i") throws -> Rect {
        return page.tree.selfRect(try #require(page.firstElement(id: id)?.ref.layoutID))
    }

    private func size(_ page: LayoutTestPage, _ id: String = "i") throws -> [CGFloat] {
        let found: Rect = try rect(page, id)
        return [found.right - found.left, found.bottom - found.top]
    }

    // MARK: - Sizes

    // CSS 2.1 §10.3.2, §10.4 and §10.6.2, CSS Sizing 3 §3.3
    @Test(arguments: [
        ("width: 24px; height: 24px", [24, 24]), ("width: 300px; height: 50px", [300, 50]), ("width: 50%; height: 30px", [300, 30]), ("width: calc(50% - 10px); height: 30px", [290, 30]),
        ("width: 0; height: 0", [0, 0]), ("width: -5px; height: 24px; width: 40px", [40, 24]), ("width: 24px; height: 24px; padding: 3px; border: 2px solid red", [34, 34]),
        ("width: 24px; height: 24px; padding: 3px; border: 2px solid red; box-sizing: border-box", [24, 24]), ("width: 5px; height: 5px; border: 4px solid red; box-sizing: border-box", [8, 8]),
        ("width: 100px; height: 20px; max-width: 60px", [60, 20]), ("width: 100px; height: 20px; min-height: 30px", [100, 30]), ("width: 100px; height: 50px; max-height: 30px", [100, 30]), ("width: 10px; min-width: 60px; height: 20px", [60, 20]), ("width: 200px; height: 30px; max-width: 10%", [60, 30]), ("zoom: 2; width: 20px; height: 10px", [40, 20]),
    ] as [(String, [CGFloat])])
    func theStyleGivesTheSize(css: String, expected: [CGFloat]) throws {
        for type: String in ["checkbox", "radio", "text"] {
            let page: LayoutTestPage = page(#"<p>a <input id="i" type="\#(type)" style="\#(css)"> b</p>"#)
            #expect(try size(page) == expected, "\(type)")
        }
    }

    @Test func aSizeLeftOutStaysAsItWas() throws {
        let own: LayoutTestPage = page(#"<p><input id="i"><input id="c" type="checkbox"></p>"#)
        let line: CGFloat = try size(own)[1]
        #expect(try size(own) == [inputWidthPx, line])
        #expect(try size(own, "c") == [line, line])

        let wide: LayoutTestPage = page(#"<p><input id="i"><input id="c" type="checkbox"></p>"#, "input { width: 80px; }")
        #expect(try size(wide) == [80, line])
        #expect(try size(wide, "c") == [80, line])

        let tall: LayoutTestPage = page(#"<p><input id="i"><input id="c" type="checkbox"></p>"#, "input { height: 80px; }")
        #expect(try size(tall) == [inputWidthPx, 80])
        #expect(try size(tall, "c") == [line, 80])
    }

    @Test(arguments: ["radio", "Radio", "CHECKBOX"])
    func aRadioIsAsSmallAsACheckbox(type: String) throws {
        let page: LayoutTestPage = page(#"<p><input id="i" type="\#(type)"><input id="c" type="checkbox"></p>"#)
        #expect(try size(page) == size(page, "c"))
    }

    // HTML §4.8.17: only an image button takes a size from its attributes.
    @Test func attributesDoNotGiveASize() throws {
        let plain: LayoutTestPage = page(#"<p><input id="i"></p>"#, "input { box-sizing: border-box; padding: 5px; }")
        let sized: LayoutTestPage = page(#"<p><input id="i" width="50" height="60"> <b id="b">after</b></p>"#, "input { box-sizing: border-box; padding: 5px; }")
        #expect(try size(sized) == size(plain))
        #expect(sized.textPoint("after", offset: 0).x > (try rect(sized)).right)
    }

    // MARK: - Around the input

    @Test func theLineMakesRoom() throws {
        let page: LayoutTestPage = page(#"<p id="p">a <input id="i" style="width: 40px; height: 90px; border: 5px solid red"> after</p><p id="next">b</p>"#)
        let input: Rect = try rect(page)
        let after: Point = page.textPoint("after", offset: 0)
        #expect(after.x >= input.right && after.x < input.right + 20)
        #expect(try size(page, "p")[1] >= 100)
        #expect(try rect(page, "next").top >= input.bottom)
    }

    @Test func aWideInputGoesToTheNextLine() throws {
        let page: LayoutTestPage = page(#"<p>a <input id="i" style="width: 100%; height: 20px"></p>"#)
        #expect(try size(page) == [600, 20])
        #expect(try rect(page).left == rect(page, "i").left)
        #expect(page.textPoint("a", offset: 0).y < (try rect(page)).top)
    }

    // CSS 2.1 §10.3.4 and §10.6.2
    @Test(arguments: ["display: block", "float: left", "position: absolute", "display: grid"])
    func aBlockHasTheSameSizeAndOneBorder(css: String) throws {
        for sizing: String in ["content-box", "border-box"] {
            let page: LayoutTestPage = page(#"<div id="d"><input id="i"></div>"#, "input { width: 60px; height: 40px; padding: 4px; border: 3px solid red; box-sizing: \(sizing); \(css) }")
            let input: Rect = try rect(page)
            let parent: Rect = try rect(page, "d")
            let outer: [CGFloat] = sizing == "border-box" ? [60, 40] : [74, 54]
            #expect(try size(page) == outer)
            #expect(input.left == parent.left && input.top == parent.top)
            if css == "display: block" { #expect(parent.bottom - parent.top == outer[1]) }
            page.frame.paint()
            let borders: Int = page.frame.displayList.filter({ Self.isRed($0) }).count
            let inline: LayoutTestPage = self.page(#"<div id="d"><input id="i"></div>"#, "input { width: 60px; height: 40px; padding: 4px; border: 3px solid red; box-sizing: \(sizing); }")
            inline.frame.paint()
            #expect(borders > 0)
            #expect(borders == inline.frame.displayList.filter({ Self.isRed($0) }).count)
        }
    }

    @Test func aFloatAroundItIsAsWide() throws {
        let page: LayoutTestPage = page(#"<div id="d"><input id="i"></div>"#, "#d { float: left; } input { width: 70px; height: 20px; }")
        #expect(try size(page, "d")[0] == 70)
    }

    // CSS Sizing 3 §5.2.1: a percentage of a width that follows from the content is not used to find it.
    @Test(arguments: [("width: 24px; height: 30px", [24, 30]), ("width: 50%; height: 30px", [200, 30])] as [(String, [CGFloat])])
    func itHasItsSizeInAButton(css: String, expected: [CGFloat]) throws {
        let page: LayoutTestPage = page(#"<p><button id="b">Pick <input id="i"> this</button></p>"#, "input { \(css) }")
        #expect(try size(page) == expected)
        let input: Rect = try rect(page)
        let this: Point = page.textPoint("this", offset: 0)
        #expect(this.x >= input.right && this.x < input.right + 20)
        #expect(try rect(page, "b").bottom >= input.bottom)
        #expect(try rect(page, "b").right > this.x)
    }

    // MARK: - Contents

    @Test(arguments: [80, 10] as [CGFloat])
    func theTextIsInTheMiddle(height: CGFloat) throws {
        let page: LayoutTestPage = page(#"<p><input id="i" value="hello"></p>"#, "input { height: \(height)px; width: 90px; }")
        page.frame.paint()
        let input: Rect = try rect(page)
        let text: Rect = try #require(page.frame.displayList.compactMap({ (op: DisplayOp) -> Rect? in
            guard case .text("hello", _, _, let rect) = op else { return nil }
            return rect
        }).first)
        #expect(abs((text.top + text.bottom) / 2 - (input.top + input.bottom) / 2) < 0.01)
        #expect(text.left == input.left)
    }

    // MARK: - Changes

    @Test(arguments: [#"<p>a <input id="i"> b</p>"#, #"<p>a <button id="b">Pick <input id="i"> this</button> b</p>"#, #"<div id="d" style="float: left"><input id="i"></div><p>b</p>"#])
    func aChangeGivesTheSameAsANewLayout(html: String) throws {
        let page: LayoutTestPage = page("<div id=\"box\">\(html)</div><p>after</p>")
        let input: ElementRef = try #require(page.firstElement(id: "i"))
        for (name, value): (String, String) in [
            ("width", "50px"), ("height", "70px"), ("box-sizing", "border-box"), ("padding", "9px"), ("width", "50%"), ("max-width", "40px"), ("max-width", "none"), ("aspect-ratio", "2 / 1"), ("height", "auto"),
            ("display", "block"), ("width", "100%"), ("position", "absolute"), ("height", "30px"), ("position", "static"), ("width", "auto"), ("display", "inline"), ("font-size", "40px"),
        ] {
            setInlineStyle(input, property: name, value: value)
            page.frame.setNeedsStyle(input.ref)
            page.frame.render()
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page)
        }
    }

    @Test func aPercentageFollowsTheWindow() throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<html><body><p><input id="i" style="width: 50%"></p></body></html>"#, rules: "html, body, p { display: block; margin: 0; }")
        for width: CGFloat in [300, 700] {
            page.frame.setViewport(width: width, height: 400)
            page.frame.setNeedsViewportResize()
            page.frame.render()
            let line: LayoutID = try #require(page.firstElement(tag: "p")?.ref.layoutID)
            #expect(try size(page)[0] == page.tree.width(line) / 2)
            expectIncrementalMatchesFull(page)
        }
    }

    private static func isRed(_ op: DisplayOp) -> Bool {
        return String(describing: op).contains(String(describing: BrowserColor(cssName: "red")))
    }
}
