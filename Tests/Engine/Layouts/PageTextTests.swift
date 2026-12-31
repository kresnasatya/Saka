import Foundation
import Testing

@testable import Engine
@testable import TestSupport

private typealias TextRange = Engine.TextRange

@Suite(.serialized)
@MainActor
struct PageTextTests {
    private static let rules: String = """
        html { width: 600px; }
        body { display: block; }
        p { display: block; }
        pre { display: block; white-space: pre; }
        """

    private func range(
        _ page: LayoutTestPage,
        _ unit: TextUnit,
        at point: Point
    ) throws -> TextRange {
        return try #require(PageText(page.laidOut).range(of: unit, atX: point.x, y: point.y))
    }

    private func string(_ page: LayoutTestPage, covering ranges: [TextRange]) throws -> String {
        let text: PageText = PageText(page.laidOut)
        return text.string(in: try #require(text.span(covering: ranges)))
    }

    private func textNode(of element: ElementRef) throws -> NodeID {
        return try #require(element.ref.children.first(where: { $0.text != nil })).id
    }

    private func lastElement(_ page: LayoutTestPage, tag: String) throws -> ElementRef {
        return try #require(treeToList(page.frame.nodes).compactMap({ $0.element }).last(where: { $0.tag == tag }))
    }

    @Test func pointInsideAWordLandsOnTheNearestGap() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>hello world</p>", rules: Self.rules)
        let node: NodeID = try textNode(of: try #require(page.firstElement(tag: "p")))

        let gap: TextRange = try range(page, .character, at: page.textPoint("world", offset: 2))

        #expect(gap.start == TextPosition(node: node, offset: 8))
        #expect(gap.end == gap.start)
    }

    @Test func pointLeftOfALineLandsOnItsStart() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>hello world</p>", rules: Self.rules)
        let node: NodeID = try textNode(of: try #require(page.firstElement(tag: "p")))
        let inside: Point = page.textPoint("hello", offset: 0)

        let gap: TextRange = try range(page, .character, at: Point(x: inside.x - 50, y: inside.y))

        #expect(gap.start == TextPosition(node: node, offset: 0))
    }

    @Test func pointBelowAllTextLandsOnTheEndOfTheLastLine() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>one</p><p>two three</p>", rules: Self.rules)
        let node: NodeID = try textNode(of: try lastElement(page, tag: "p"))
        let inside: Point = page.textPoint("two", offset: 0)

        let gap: TextRange = try range(page, .character, at: Point(x: inside.x + 500, y: inside.y + 400))

        #expect(gap.start == TextPosition(node: node, offset: 9))
    }

    @Test func wordUnitCoversTheWordUnderThePoint() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>hello wonderful world</p>", rules: Self.rules)

        let word: TextRange = try range(page, .word, at: page.textPoint("wonderful", offset: 4))

        #expect(try string(page, covering: [word]) == "wonderful")
    }

    @Test func wordUnitOnTheLastLetterStillCoversTheWord() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>hello world</p>", rules: Self.rules)
        let start: Point = page.textPoint("hello", offset: 4)
        let end: Point = page.textPoint("hello", offset: 5)

        let word: TextRange = try range(page, .word, at: Point(x: (start.x + end.x) / 2 + 1, y: start.y))

        #expect(try string(page, covering: [word]) == "hello")
    }

    @Test func wordUnitStopsAtPunctuation() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>say hello, world</p>", rules: Self.rules)

        let word: TextRange = try range(page, .word, at: page.textPoint("hello", offset: 2))

        #expect(try string(page, covering: [word]) == "hello")
    }

    @Test func paragraphUnitCoversTheWholeBlock() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>one two</p><p>three four</p>", rules: Self.rules)

        let paragraph: TextRange = try range(page, .paragraph, at: page.textPoint("four", offset: 1))

        #expect(try string(page, covering: [paragraph]) == "three four")
    }

    @Test func textAcrossBlocksIsJoinedByANewline() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>one two</p><p>three four</p>", rules: Self.rules)
        let from: TextRange = try range(page, .character, at: page.textPoint("two", offset: 0))
        let to: TextRange = try range(page, .character, at: page.textPoint("three", offset: 5))

        #expect(try string(page, covering: [from, to]) == "two\nthree")
        #expect(try string(page, covering: [to, from]) == "two\nthree")
    }

    @Test func lineBreakElementBecomesANewline() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>one<br>two</p>", rules: Self.rules)

        let paragraph: TextRange = try range(page, .paragraph, at: page.textPoint("two", offset: 1))

        #expect(try string(page, covering: [paragraph]) == "one\ntwo")
    }

    @Test func softWrapBecomesASpace() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<p>alpha beta gamma delta epsilon</p>",
            rules: Self.rules + "html { width: 90px; }"
        )
        let p: ElementRef = try #require(page.firstElement(tag: "p"))
        try #require(page.lineIDs(in: p).count > 1)

        let paragraph: TextRange = try range(page, .paragraph, at: page.textPoint("alpha", offset: 1))

        #expect(try string(page, covering: [paragraph]) == "alpha beta gamma delta epsilon")
    }

    // CSS Text 3 §3
    @Test func onlyRealLineBreaksOfWrappedTextAreCopied() throws {
        let source: String = "aaaa bbbb  cccc \n\ndd eeeeeeeee"
        let page: LayoutTestPage = LayoutTestPage(html: "<p style='white-space: pre-wrap; width: 90px'>\(source)</p>", rules: Self.rules)
        let first: TextRange = try range(page, .character, at: page.textPoint("aaaa ", offset: 0))
        let last: TextRange = try range(page, .character, at: page.textPoint("eeeeeeeee", offset: 9))
        #expect(page.lineIDs(in: try #require(page.firstElement(tag: "p"))).count > 3)
        #expect(try string(page, covering: [first, last]) == "aaaa bbbb  cccc \ndd eeeeeeeee")
    }

    @Test func preformattedLinesKeepTheirNewlines() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<pre>let a = 1\nlet b = 2</pre>",
            rules: Self.rules
        )

        let paragraph: TextRange = try range(page, .paragraph, at: page.textPoint("let b", offset: 1))

        #expect(try string(page, covering: [paragraph]) == "let a = 1\nlet b = 2")
    }

    @Test func selectionSurvivesTheTextWrappingDifferently() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<p>alpha beta gamma delta epsilon</p>",
            rules: Self.rules
        )
        let from: TextRange = try range(page, .character, at: page.textPoint("beta", offset: 0))
        let to: TextRange = try range(page, .character, at: page.textPoint("delta", offset: 5))

        page.frame.setStyleRules(CSSParser(Self.rules + "html { width: 90px; }").parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        try #require(page.lineIDs(in: try #require(page.firstElement(tag: "p"))).count > 1)

        #expect(try string(page, covering: [from, to]) == "beta gamma delta")
    }

    @Test func positionInTextThatIsNoLongerLaidOutResolvesToNothing() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>hello world</p>", rules: Self.rules)
        let gone: TextPosition = TextPosition(node: NodeID(raw: 999_999), offset: 0)

        #expect(PageText(page.laidOut).span(covering: [TextRange(start: gone, end: gone)]) == nil)
    }

    @Test func textIsFoundWhereScrollingAndTransformsShowIt() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: """
            <div id="box"><div id="moved"><p id="a">inside</p></div><p id="b">beside</p><div id="tall"></div></div>\
            <p id="c">after</p>
            """,
            rules: Self.rules + """
                div { display: block; }
                #box { overflow: scroll; height: 100px; }
                #moved { transform: translate(40px, 10px); }
                #tall { height: 500px; }
                """
        )
        let box: ElementRef = try #require(page.firstElement(id: "box"))
        page.frame.dom.setScrollOffset(30, of: box.id)

        for (id, word, shift): (String, String, Point) in [
            ("a", "inside", Point(x: 40, y: -20)), ("b", "beside", Point(x: 0, y: -30)), ("c", "after", Point(x: 0, y: 0)),
        ] {
            let element: ElementRef = try #require(page.firstElement(id: id))
            let laidOut: Point = page.textPoint(word, offset: 2)
            let gap: TextRange = try range(page, .character, at: Point(x: laidOut.x + shift.x, y: laidOut.y + shift.y))
            #expect(gap.start == TextPosition(node: try textNode(of: element), offset: 2))
        }
    }

    // CSS Transforms 1 §2: transforms apply to transformable elements, and an inline box that is
    // not replaced is not one of them.
    @Test func aTransformDoesNotMoveInlineTextBesideABlock() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div><span id="s">word</span><p>block</p></div>"#,
            rules: Self.rules + "div { display: block; } #s { transform: translate(60px, 0px); }"
        )
        let span: ElementRef = try #require(page.firstElement(id: "s"))
        let gap: TextRange = try range(page, .character, at: page.textPoint("word", offset: 2))

        #expect(gap.start == TextPosition(node: try textNode(of: span), offset: 2))
    }

    @Test func textOfNestedBoxesKeepsThePageOrder() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<p>first</p><div><p>b</p><div><p>c</p><p>d</p></div><p>e</p></div><p>last</p>",
            rules: Self.rules + "div { display: block; }"
        )
        let first: TextRange = try range(page, .paragraph, at: page.textPoint("first", offset: 1))
        let last: TextRange = try range(page, .paragraph, at: page.textPoint("last", offset: 1))

        #expect(try string(page, covering: [last, first]) == "first\nb\nc\nd\ne\nlast")
    }

    @Test func textFiveThousandLevelsDownIsFound() async {
        await #expect(processExitsWith: .success) { try await Self.findDeepText(depth: 5000) }
    }

    private static func findDeepText(depth: Int) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=\"box\"><p>deep</p></div>", rules: rules + "div { display: block; }")
        let box: ElementRef = try #require(page.firstElement(id: "box"))
        let point: Point = page.textPoint("deep", offset: 2)
        var tree: LayoutTree = page.tree
        tree.nestContents(of: try #require(box.ref.layoutID), depth: depth)
        var found: TextRange? = nil
        withStackUsed(mostOfTheStack, {
            CommittedGeometry.read({ found = PageText(LaidOutDocument(dom: page.frame.dom, tree: tree)).range(of: .character, atX: point.x, y: point.y) })
        })
        #expect(found?.start.offset == 2)
    }

    @Test func pageWithoutTextHasNoPositions() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p></p>", rules: Self.rules)

        #expect(PageText(page.laidOut).range(of: .character, atX: 10, y: 10) == nil)
    }
}
