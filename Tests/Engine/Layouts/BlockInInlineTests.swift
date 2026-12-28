import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct BlockInInlineTests {
    private static let rules: String = """
        html { width: 600px; }
        body, div, p { display: block; }
        .box { height: 20px; }
        """

    // MARK: - Splitting

    @Test(arguments: ["<x-app>BOXES</x-app>", "<x-app><x-part>BOXES</x-part></x-app>", "<x-app>\n  <span>BOXES</span>\n</x-app>"])
    func blocksInAnInlineWrapperAreLaidOutLikeBlocksInABlock(wrapper: String) throws {
        let boxes: String = #"<div class="box" id="a">one</div><div class="box" id="b">two</div>"#
        let page: LayoutTestPage = makePage("<div id=\"host\">" + wrapper.replacingOccurrences(of: "BOXES", with: boxes) + "</div>")
        let a: LayoutID = try block("a", in: page)
        let b: LayoutID = try block("b", in: page)

        #expect(page.tree.width(a) == 600)
        #expect(page.tree.x(b) == page.tree.x(a))
        #expect(page.tree.y(b) == page.tree.y(a) + 20)
        #expect(page.tree.height(try block("host", in: page)) == 40)
    }

    @Test func textAroundTheBlockStaysOnItsLines() throws {
        let page: LayoutTestPage = makePage(#"<div id="host">before <span>a<div id="d">block</div>b</span> after</div>"#)
        #expect(try texts("host", in: page) == [["before", "a"], ["block"], ["b", "after"]])
    }

    @Test func textInsideTheSplitElementKeepsItsStyle() throws {
        let page: LayoutTestPage = makePage(#"<div id="host"><span>a<div>block</div>b</span></div>"#, extra: "span { font-size: 30px; }")
        let host: LayoutID = try block("host", in: page)
        #expect(treeToList(page.tree, host).filter({ page.tree.isText($0) }).map({ page.tree.font($0).size }) == [30, 30, 30])
    }

    @Test func aHiddenOrAbsoluteBlockDoesNotSplitTheLine() throws {
        for style in ["display: none", "display: block; position: absolute"] {
            let page: LayoutTestPage = makePage("<div id=\"host\">a <span>b <em style=\"\(style)\"></em>c</span> d</div>")
            #expect(try texts("host", in: page) == [["a", "b", "c", "d"]])
        }
    }

    @Test func aButtonIsNotSplit() throws {
        let page: LayoutTestPage = makePage(#"<div id="host">a <button><div>press</div></button> b</div>"#)
        let host: LayoutID = try block("host", in: page)
        #expect(page.tree.childrenIDs(of: host).allSatisfy({ page.tree.isLine($0) }))
    }

    @Test func aFloatFitsTheWidestBlockInside() throws {
        let inline: LayoutTestPage = makePage(#"<div id="f" style="float:left"><x-a><div>short</div><div>much longer text</div></x-a></div>"#)
        let plain: LayoutTestPage = makePage(#"<div id="f" style="float:left"><div>short</div><div>much longer text</div></div>"#)
        #expect(inline.tree.width(try block("f", in: inline)) == plain.tree.width(try block("f", in: plain)))
    }

    // MARK: - Borders and backgrounds

    @Test func theStartAndEndBordersGoOnlyOnTheRealEnds() throws {
        let page: LayoutTestPage = makePage(
            #"<div id="host"><span id="s">one<div>two</div>three<div>four</div>five</span></div>"#,
            extra: "#s { padding: 0 6px; border: 2px solid red; }"
        )
        let span: NodeID = try #require(page.firstElement(id: "s")).id
        let fragments: [InlineBoxFragment] = treeToList(page.tree, try block("host", in: page))
            .filter({ page.tree.isLine($0) })
            .flatMap({ page.tree[line: $0].inlineBoxes.fragments })

        #expect(fragments.map(\.dom) == [span, span, span])
        #expect(fragments.map(\.opens) == [true, false, false])
        #expect(fragments.map(\.closes) == [false, false, true])
    }

    @Test func spaceBetweenTagsDrawsNoBorder() throws {
        let page: LayoutTestPage = makePage(
            "<div id=\"host\"><span>\n<div class=\"box\">two</div>\n</span></div>", extra: "span { border: 2px solid red; }"
        )
        #expect(page.tree.height(try block("host", in: page)) == 20)
        #expect(treeToList(page.tree, page.tree.rootID).filter({ page.tree.isLine($0) }).allSatisfy({
            page.tree[line: $0].inlineBoxes.fragments.isEmpty
        }))
    }

    @Test(arguments: [
        "<span>one<div>two</div></span>", "<x-a><span>one</span><div>two</div></x-a>", "<span>one</span><div>two</div>",
    ])
    func theBackgroundCoversTheTextAndNotTheBlock(content: String) throws {
        let page: LayoutTestPage = makePage("<div id=\"host\">\(content)</div>", extra: "span { background-color: yellow; }")
        page.frame.setNeedsPaint()
        page.frame.paint()
        let yellow: [Rect] = page.frame.displayList.flatMap(Self.rects).filter({ $0.color == BrowserColor.parse("yellow") }).map(\.rect)
        let line: LayoutID = try #require(treeToList(page.tree, try block("host", in: page)).first(where: { page.tree.isLine($0) }))

        #expect(yellow.count == 1)
        #expect((yellow.first?.bottom ?? .infinity) <= page.tree.y(line) + page.tree.height(line))
        #expect((yellow.first?.right ?? .infinity) < page.tree.x(line) + 100)
    }

    // MARK: - Changes

    @Test func addingAndRemovingABlockSplitsAndJoinsTheText() throws {
        let page: LayoutTestPage = makePage(#"<div id="host">a <span id="s">b <i id="i">c</i></span> d</div>"#)
        #expect(try texts("host", in: page) == [["a", "b", "c", "d"]])

        try run("var d = document.createElement('div'); d.textContent = 'new'; document.getElementById('i').appendChild(d);", in: page)
        #expect(try texts("host", in: page) == [["a", "b", "c"], ["new"], ["d"]])
        expectIncrementalMatchesFull(page)

        try run("document.getElementById('i').removeChild(d);", in: page)
        #expect(try texts("host", in: page) == [["a", "b", "c", "d"]])
        expectIncrementalMatchesFull(page)
    }

    @Test(arguments: [
        ("s.appendChild(fresh)", [["a", "b"], ["two"], ["c", "new", "d"]]),
        ("s.insertBefore(fresh, s.firstChild)", [["a", "new", "b"], ["two"], ["c", "d"]]),
        ("s.insertBefore(fresh, two)", [["a", "b", "new"], ["two"], ["c", "d"]]),
        ("two.appendChild(fresh)", [["a", "b"], ["two", "new"], ["c", "d"]]),
        ("host.appendChild(fresh)", [["a", "b"], ["two"], ["c", "d", "new"]]),
        ("host.insertBefore(fresh, s)", [["a", "new", "b"], ["two"], ["c", "d"]]),
        ("s.firstChild.data = 'B'", [["a", "B"], ["two"], ["c", "d"]]),
        ("s.removeChild(two)", [["a", "b", "c", "d"]]),
        ("host.removeChild(s)", [["a", "d"]]),
        ("s.innerHTML = 'x'", [["a", "x", "d"]]),
    ])
    func scriptsChangeASplitElement(code: String, expected: [[String]]) throws {
        let page: LayoutTestPage = makePage(#"<div id="host">a <span id="s">b<div id="two">two</div>c</span> d</div>"#)
        try run("""
            var host = document.getElementById('host'), s = document.getElementById('s'), two = document.getElementById('two');
            var fresh = document.createElement('b'); fresh.textContent = 'new';
            \(code);
            """, in: page)
        #expect(try texts("host", in: page) == expected)
        expectIncrementalMatchesFull(page)
    }

    @Test func appendingAWrapperThatHoldsABlockSplitsIt() throws {
        let page: LayoutTestPage = makePage(#"<div id="host"><p>first</p></div>"#)
        try run("""
            var wrapper = document.createElement('x-app');
            wrapper.innerHTML = 'text<div>block</div>';
            document.getElementById('host').appendChild(wrapper);
            """, in: page)
        #expect(try texts("host", in: page) == [["first"], ["text"], ["block"]])
        expectIncrementalMatchesFull(page)
    }

    @Test func showingHidingAndRepositioningANestedBlockUpdatesTheSplit() throws {
        let page: LayoutTestPage = makePage(
            #"<div id="host">a <span>b <i><em id="e">c</em></i></span> d</div>"#,
            extra: ".block { display: block; } .none { display: none; } .out { display: block; position: absolute; }"
        )
        let steps: [(name: String, expected: [[String]])] = [
            ("block", [["a", "b"], ["c"], ["d"]]), ("none", [["a", "b", "d"]]), ("block", [["a", "b"], ["c"], ["d"]]),
            ("", [["a", "b", "c", "d"]]), ("out", [["a", "b", "d"], ["c"]]), ("block", [["a", "b"], ["c"], ["d"]]),
        ]
        for step in steps {
            try run("document.getElementById('e').setAttribute('class', '\(step.name)');", in: page)
            #expect(try texts("host", in: page) == step.expected, "class '\(step.name)'")
            expectIncrementalMatchesFull(page)
        }
    }

    @Test func aNarrowerPageWrapsTheTextAroundTheBlock() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div id="host">one two three four <span>five<div id="d">block</div>six</span></div>"#,
            rules: "html, body, div { display: block; }"
        )
        page.frame.setViewport(width: 120, height: 600)
        page.frame.setNeedsViewportResize()
        page.frame.render()
        #expect(page.tree.width(try block("d", in: page)) < 120)
        expectIncrementalMatchesFull(page)
    }

    @Test func aLinkAroundABlockCanStillBeClicked() throws {
        let page: LayoutTestPage = makePage(#"<div><a href="/there"><div id="d" class="box">block</div></a></div>"#)
        page.frame.setURL(WebURL("https://example.com/"))
        let d: LayoutID = try block("d", in: page)
        #expect(page.frame.linkURL(at: page.tree.x(d) + 5, y: page.tree.y(d) + 5)?.toString() == "https://example.com/there")
    }

    // MARK: - Helpers

    private func makePage(_ body: String, extra: String = "") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: body, rules: Self.rules + extra)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }

    private func run(_ code: String, in page: LayoutTestPage) throws {
        page.frame.js.run(script: "change", code: code)
        page.frame.setNeedsRender()
        page.frame.render()
    }

    private func block(_ id: String, in page: LayoutTestPage) throws -> LayoutID {
        let element: ElementRef = try #require(page.firstElement(id: id))
        return try #require(page.firstBlockID(in: element))
    }

    private func texts(_ id: String, in page: LayoutTestPage) throws -> [[String]] {
        let tree: LayoutTree = page.tree
        return treeToList(tree, try block(id, in: page)).filter({ tree.isLine($0) }).map({ line in
            tree.childrenIDs(of: line).filter({ tree.isText($0) })
                .flatMap({ tree.textString($0).split(separator: " ").map(String.init) })
        }).filter({ !$0.isEmpty })
    }

    private static func rects(_ op: DisplayOp) -> [(rect: Rect, color: BrowserColor)] {
        if case .rect(let rect, let color) = op { return [(rect, color)] }
        return []
    }
}
