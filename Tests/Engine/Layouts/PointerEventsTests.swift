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

    // MARK: - Scripts

    @Test(arguments: [
        ("getComputedStyle(x).pointerEvents", "auto"), ("x.style.pointerEvents = 'none'; x.style.pointerEvents + getComputedStyle(x).pointerEvents", "nonenone"),
        ("x.parentNode.style.pointerEvents = 'NONE'; getComputedStyle(x).pointerEvents", "none"), ("x.style.pointerEvents", ""),
        ("x.style.pointerEvents = 'none'; var r = x.getBoundingClientRect(); document.elementFromPoint(r.left + 5, r.top + 5).id", "under"),
    ])
    func scriptsSeeTheValue(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><div id=under><p id=x>word</p></div></body></html>", rules: Self.rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "var x = document.getElementById('x')")
        #expect(page.frame.js.evaluate("(0, eval)(`\(code)`)") == expected)
        withExtendedLifetime(page, {})
    }
}
