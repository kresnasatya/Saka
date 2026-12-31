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
        let page: LayoutTestPage = Self.page(script: "root.innerHTML = '<p>one</p><p>two</p>'")
        #expect(Self.shownText(page) == "one two after")
        #expect(try Self.top(of: "after", in: page) - Self.top(of: "host", in: page) == 40)
        expectIncrementalMatchesFull(page)
    }

    @Test func anEmptyShadowTreeHidesTheChildren() throws {
        let page: LayoutTestPage = Self.page(script: "")
        #expect(Self.shownText(page) == "after")
        expectIncrementalMatchesFull(page)
    }

    @Test(arguments: [
        ("root.append('text')", "one text after"), ("root.prepend(make('p', 'zero'))", "zero one after"), ("root.firstChild.remove()", "after"), ("root.firstChild.textContent = 'changed'", "changed after"),
        ("root.replaceChildren(make('p', 'x'), make('p', 'y'))", "x y after"), ("root.innerHTML = 'plain'", "plain after"), ("host.append(make('p', 'more light'))", "one after"),
        ("document.getElementById('light').textContent = 'still hidden'", "one after"), ("host.insertBefore(make('p', 'more'), host.firstChild)", "one after"),
        ("document.body.append(host)", "after one"), ("host.remove()", "after"), ("host.after(root.firstChild)", "one after"),
        ("var inner = make('div', ''); root.append(inner); inner.attachShadow({ mode: 'open' }).append(make('p', 'nested'))", "one nested after"),
    ])
    func laterChangesAreFollowed(change: String, expected: String) {
        let page: LayoutTestPage = Self.page(script: "root.append(make('p', 'one'))")
        page.frame.js.run(script: "change", code: change)
        page.frame.render()
        #expect(Self.shownText(page) == expected)
        expectIncrementalMatchesFull(page)
    }

    @Test func theShadowTreeInheritsFromTheHost() throws {
        let page: LayoutTestPage = Self.page(script: "host.style = 'font-size: 30px; --size: 7px'; root.innerHTML = '<p>big</p><div style=\"height: var(--size)\"></div>'")
        let root: NodeID = try Self.shadowRoot(in: page)
        let sizes: [CGFloat] = treeToList(page.ref(of: root)).filter({ $0.element != nil }).map({ $0.style.computed.text.font.size })
        #expect(sizes == [30, 30])
        #expect(try Self.top(of: "after", in: page) - Self.top(of: "host", in: page) == 27)
        page.frame.js.run(script: "change", code: "host.style = 'font-size: 10px; --size: 9px'")
        page.frame.render()
        #expect(try Self.top(of: "after", in: page) - Self.top(of: "host", in: page) == 29)
        expectIncrementalMatchesFull(page)
    }

    // MARK: - Pointer and keyboard

    @Test func aPointFindsTheNodeInside() throws {
        let page: LayoutTestPage = Self.page(script: "root.innerHTML = '<p id=target>target</p>'")
        let point: Point = page.textPoint("target", offset: 1)
        let hit: LayoutHit = try #require(page.laidOut.hitTest(page.tree.rootID, x: point.x, y: point.y))
        let node: DOMRef = page.ref(of: hit.dom)
        #expect((node.element ?? node.parent?.element)?.attributes["id"] == "target")
    }

    @Test func tabReachesWhatIsShown() throws {
        let page: LayoutTestPage = Self.page(script: "root.innerHTML = '<input id=inside>'; host.append(document.createElement('input'))")
        _ = page.tab.advanceTab()
        let focused: NodeID = try #require(page.frame.focus)
        #expect(page.frame.dom.element(focused)?.attributes["id"] == "inside")
    }

    // MARK: - Helpers

    private static func page(script: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setStyleRules(CSSParser(rules, origin: .userAgent).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: """
            function make(tag, text) { var element = document.createElement(tag); element.textContent = text; return element; }
            var host = document.getElementById('host'), root = host.attachShadow({ mode: 'open' }); \(script)
        """)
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
