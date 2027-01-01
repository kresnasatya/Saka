import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ShadowTreeLayoutTests {
    private static let html: String = "<div id=host><p id=light>light</p></div><p id=after>after</p>"
    private static let rules: String = "html { width: 600px; } body, div, p { display: block; } p { height: 20px; }"

    // MARK: - What is shown

    @Test func theShadowTreeTakesThePlaceOfTheChildren() throws {
        let page: LayoutTestPage = Self.page("<p>one</p><p>two</p>")
        #expect(Self.shownText(page) == "one two after")
        #expect(try Self.top(of: "after", in: page) - Self.top(of: "host", in: page) == 40)
        expectIncrementalMatchesFull(page)
    }

    @Test func anEmptyShadowTreeHidesTheChildren() throws {
        let page: LayoutTestPage = Self.page("")
        #expect(Self.shownText(page) == "after")
        expectIncrementalMatchesFull(page)
    }

    @Test(arguments: [
        ([.addText("text", into: "host/shadow")], "one text after"), ([.add("p", ["id": "new"], into: "host/shadow", before: "host/shadow/first"), .text("zero", in: "new")], "zero one after"),
        ([.remove("host/shadow/first")], "after"), ([.text("changed", in: "host/shadow/first")], "changed after"), ([.markup("<p>x</p><p>y</p>", in: "host/shadow")], "x y after"), ([.markup("plain", in: "host/shadow")], "plain after"),
        ([.add("p", ["id": "new"], into: "host"), .text("more light", in: "new")], "one after"), ([.text("still hidden", in: "light")], "one after"), ([.add("p", ["id": "new"], into: "host", before: "host/first"), .text("more", in: "new")], "one after"),
        ([.move("host", into: "body")], "after one"), ([.remove("host")], "after"), ([.move("host/shadow/first", into: "body", before: "after")], "one after"),
    ] as [([PageEdit], String)])
    func laterChangesAreFollowed(edits: [PageEdit], expected: String) {
        let page: LayoutTestPage = Self.page("<p>one</p>")
        page.apply(edits)
        #expect(Self.shownText(page) == expected)
        expectIncrementalMatchesFull(page)
    }

    @Test func aShadowTreeInsideAnotherIsShown() {
        let page: LayoutTestPage = Self.page("<p>one</p><div id=inner></div>")
        page.attachShadow(to: page.node("inner"), "<p>nested</p>")
        page.frame.render()
        #expect(Self.shownText(page) == "one nested after")
        expectIncrementalMatchesFull(page)
    }

    @Test func theShadowTreeInheritsFromTheHost() throws {
        let page: LayoutTestPage = Self.page("<p>big</p><div style=\"height: var(--size)\"></div>")
        page.apply([.attribute("style", of: "host", to: "font-size: 30px; --size: 7px")])
        let root: NodeID = try Self.shadowRoot(in: page)
        let sizes: [CGFloat] = treeToList(page.ref(of: root)).filter({ $0.element != nil }).map({ $0.style.computed.text.font.size })
        #expect(sizes == [30, 30])
        #expect(try Self.top(of: "after", in: page) - Self.top(of: "host", in: page) == 27)
        page.apply([.attribute("style", of: "host", to: "font-size: 10px; --size: 9px")])
        #expect(try Self.top(of: "after", in: page) - Self.top(of: "host", in: page) == 29)
        expectIncrementalMatchesFull(page)
    }

    // MARK: - Pointer and keyboard

    @Test func aPointFindsTheNodeInside() throws {
        let page: LayoutTestPage = Self.page("<p id=target>target</p>")
        let point: Point = page.textPoint("target", offset: 1)
        let hit: LayoutHit = try #require(page.laidOut.hitTest(page.tree.rootID, x: point.x, y: point.y))
        let node: DOMRef = page.ref(of: hit.dom)
        #expect((node.element ?? node.parent?.element)?.attributes["id"] == "target")
    }

    @Test func tabReachesWhatIsShown() throws {
        let page: LayoutTestPage = Self.page("<input id=inside>")
        page.apply([.add("input", into: "host")])
        _ = page.tab.advanceTab()
        let focused: NodeID = try #require(page.frame.focus)
        #expect(page.frame.dom.element(focused)?.attributes["id"] == "inside")
    }

    // MARK: - Helpers

    private static func page(_ markup: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setStyleRules(CSSParser(rules, origin: .userAgent).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        page.attachShadow(to: page.node("host"), markup)
        page.frame.render()
        return page
    }

    private static func element(_ id: String, in page: LayoutTestPage) throws -> ElementRef {
        return try #require(page.firstElement(id: id))
    }

    private static func shadowRoot(in page: LayoutTestPage) throws -> NodeID {
        return try #require(page.frame.dom.shadowRoot(of: element("host", in: page).id))
    }

    private static func top(of id: String, in page: LayoutTestPage) throws -> CGFloat {
        return page.tree.y(try #require(page.firstBlockID(in: element(id, in: page))))
    }

    private static func shownText(_ page: LayoutTestPage) -> String {
        let tree: LayoutTree = page.tree
        return treeToList(tree, tree.rootID).filter({ tree.isLine($0) }).flatMap({ (line: LayoutID) -> [String] in
            if let boxes: [InlineBox] = tree.currentInlineBoxes(line) { return boxes.map({ tree.inlineText($0) }) }
            return tree.childrenIDs(of: line).filter({ tree.isText($0) }).map({ tree.textString($0) })
        }).joined(separator: " ")
    }
}
