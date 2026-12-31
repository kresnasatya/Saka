import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct VisibilityTests {
    private static let rules: String = "html { width: 600px; } body, div, p { display: block; } div { background-color: gold; border: 1px solid red; } .off { visibility: hidden; } .on { visibility: visible; }"

    // MARK: - Paint

    @Test(arguments: [
        ("<div class=off>hidden</div><p>shown</p>", "shown"), ("<div class=off><p>also hidden</p><p class=on>shown</p></div>", "shown"), ("<p>a <span class=off>b</span> <span>c</span></p>", "a c"),
        ("<div class=off><button>x</button><input value=y></div><p>z</p>", "z"), ("<div style='visibility: collapse'>x</div><p>z</p>", "z"), ("<div style='visibility: nonsense'>x</div>", "x"),
    ])
    func hiddenTextIsNotPainted(html: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: Self.rules)
        page.frame.paint()
        #expect(Self.texts(page) == expected)
    }

    @Test func aHiddenBoxKeepsItsPlaceButPaintsNothing() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=a>x</div><p id=b>y</p>", rules: Self.rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.paint()
        let shown: Int = page.frame.displayList.count
        let top: CGFloat = try Self.topOfParagraph(page)
        page.frame.js.run(script: "test", code: "var a = document.getElementById('a'); a.style.visibility = 'hidden'")
        page.frame.render()
        page.frame.paint()
        #expect(Self.texts(page) == "y")
        #expect(page.frame.displayList.count < shown - 1)
        #expect(try Self.topOfParagraph(page) == top)
        #expect(page.frame.js.evaluate("getComputedStyle(a).visibility + getComputedStyle(document.getElementById('b')).visibility") == "hiddenvisible")
        page.frame.js.run(script: "test", code: "a.style.visibility = ''")
        page.frame.render()
        page.frame.paint()
        #expect(page.frame.displayList.count == shown)
    }

    @Test func aHiddenIframeShowsNothing() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.tab.browser?.advanceFrame()
            page.tab.rootFrame.paint()
            let shown: Int = page.tab.rootFrame.displayList.count
            page.outer.run(script: "test", code: "f.style.visibility = 'hidden'")
            page.tab.rootFrame.render()
            page.tab.rootFrame.paint()
            #expect(page.tab.rootFrame.displayList.count < shown)
            #expect(!page.tab.rootFrame.displayList.contains(where: { String(describing: $0).contains("inner") }))
        }
    }

    // MARK: - Pointer and keyboard

    @Test func aHiddenBoxDoesNotCatchClicks() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=under><div id=over class=off><p id=top class=on>on</p><p id=gone>off</p></div></div>", rules: Self.rules)
        #expect(try Self.hit("on", in: page) == "top")
        #expect(try Self.hit("off", in: page) == "under")
    }

    @Test func tabSkipsWhatIsHidden() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<input class=off><input id=second>", rules: Self.rules)
        _ = page.tab.advanceTab()
        #expect(page.frame.focus.flatMap({ page.frame.dom.element($0)?.attributes["id"] }) == "second")
    }

    // MARK: - Helpers

    private static func topOfParagraph(_ page: LayoutTestPage) throws -> CGFloat {
        let paragraph: ElementRef = try #require(page.firstElement(tag: "p"))
        return page.tree.y(try #require(page.firstBlockID(in: paragraph)))
    }

    private static func hit(_ word: String, in page: LayoutTestPage) throws -> String? {
        let point: Point = page.textPoint(word, offset: 1)
        var node: DOMRef? = page.laidOut.hitTest(page.tree.rootID, x: point.x, y: point.y).map({ page.ref(of: $0.dom) })
        while let current: DOMRef = node, current.element?.attributes["id"] == nil { node = current.parent }
        return node?.element?.attributes["id"]
    }

    private static func texts(_ page: LayoutTestPage) -> String {
        return page.frame.displayList.compactMap({ (op: DisplayOp) -> String? in
            guard case .text(let text, _, _, _) = op else { return nil }
            let trimmed: String = text.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? nil : trimmed
        }).joined(separator: " ")
    }
}
