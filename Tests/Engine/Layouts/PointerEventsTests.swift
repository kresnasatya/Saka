import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PointerEventsTests {
    private static let rules: String = "html, body, div, p { display: block; } .none { pointer-events: none; } .auto { pointer-events: auto; }"

    // MARK: - Hit testing

    // CSS UI 4 §6.2: only the box itself is left out. The value is inherited, so its children are too unless they say otherwise.
    @Test(arguments: [
        ("<div id=under><p id=x>word</p></div>", "x"), ("<div id=under><p id=x class=none>word</p></div>", "under"), ("<div id=under class=none><p id=x>word</p></div>", "none"),
        ("<div id=under class=none><p id=x class=auto>word</p></div>", "x"), ("<div id=under><p id=x>a <span id=s class=none>word</span></p></div>", "x"),
        ("<div id=under><p id=x style='pointer-events: nonsense'>word</p></div>", "x"), ("<div class=none><p id=x style='pointer-events: initial'>word</p></div>", "x"),
        ("<div id=under class=none><p id=x style='pointer-events: inherit'>word</p></div>", "none"),
    ])
    func boxesCanLetTheMouseThrough(html: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body class=\(expected == "none" ? "none" : "auto")>\(html)</body></html>", rules: Self.rules)
        let point: Point = page.textPoint("word", offset: 1)
        var node: DOMRef? = page.laidOut.hitTest(page.tree.rootID, x: point.x, y: point.y).map({ page.ref(of: $0.dom) })
        while let current: DOMRef = node, current.element?.attributes["id"] == nil { node = current.parent }
        #expect(node?.element?.attributes["id"] ?? "none" == expected)
    }

    // MARK: - Changes

    @Test(arguments: [("x", "auto", "auto", "x"), ("x", "none", "none", "under"), ("under", "NONE", "none", "html")])
    func aNewValueIsFollowed(changed: String, value: String, expected: String, hit: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><div id=under><p id=x>word</p></div></body></html>", rules: Self.rules + " body { pointer-events: none; } #under { pointer-events: auto; }")
        page.apply([.style("pointer-events", of: changed, to: value)])
        #expect(page.style("pointer-events") == expected)
        let box: Rect = try #require(page.frame.boundingRect(of: page.node("x")))
        #expect(page.frame.element(at: Point(x: box.left + 5, y: box.top + 5)) == page.node(hit))
    }
}
