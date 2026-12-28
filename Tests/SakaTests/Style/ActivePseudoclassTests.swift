import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// Selectors 4 §9.2 and HTML §4.16.3
@Suite(.serialized)
@MainActor
struct ActivePseudoclassTests {
    nonisolated private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    private static let ids: [String] = ["box", "a", "in", "b", "l", "c", "far"]
    private static let html: String = """
        <div id="box"><p id="a">press <i id="in">inner</i></p><p id="b">next</p></div><label id="l" for="c">label</label><p id="far"><button id="c">field</button>away</p>
        """

    @Test(arguments: [
        (":active", "press", "box,a"), (":active", "inner", "box,a,in"), ("#a:active", "press", "a"), ("#a:active + p", "press", "b"), ("#a:active ~ p", "press", "b"), ("#a:active i", "press", "in"), ("div:active > p", "press", "a,b"),
        ("#b:active", "press", ""), (":is(#a:active) i", "press", "in"), ("p:not(:active)", "press", "b,far"), ("div:has(#a:active)", "press", "box"), (":active", "label", "l,c"), ("#box:active", "away", ""),
    ])
    func itLastsWhileTheButtonIsDown(selector: String, text: String, expected: String) {
        let page: LayoutTestPage = Self.page("\(selector) { background-color: red }")
        let before: String = Self.styled(page)
        page.tab.press(Self.input(page, text))
        page.frame.render()
        #expect(Self.styled(page) == expected)
        page.tab.release(Self.input(page, text))
        page.frame.render()
        #expect(Self.styled(page) == before)
    }

    @Test func itStaysWhenTheMouseMovesAway() {
        let page: LayoutTestPage = Self.page("p:active { background-color: red }")
        page.tab.press(Self.input(page, "press"))
        page.tab.move(Self.input(page, "away"))
        page.frame.render()
        page.frame.render()
        #expect(Self.styled(page) == "a")
        page.tab.release(Self.input(page, "away"))
        page.frame.render()
        #expect(Self.styled(page) == "")
    }

    @Test func aReleaseOutsideThePageEndsIt() {
        let page: LayoutTestPage = Self.page("p:active { background-color: red }")
        page.tab.press(Self.input(page, "press"))
        page.tab.release(MouseInput(position: Point(x: -50, y: -50)))
        page.frame.render()
        #expect(Self.styled(page) == "")
    }

    @Test func eventHandlersSeeIt() {
        let page: LayoutTestPage = Self.page("")
        page.frame.js.run(script: "test", code: """
            var log = [], a = document.getElementById('a');
            ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click'].forEach(function (type) { a.addEventListener(type, function () { log.push(a.matches(':active')); }); });
            """)
        page.tab.click(x: Self.input(page, "press").position.x, y: Self.input(page, "press").position.y)
        #expect(page.frame.js.evaluate("log.join()") == "true,true,false,false,false")
        #expect(page.frame.js.evaluate("a.click(); String(log[5])") == "false")
    }

    @Test func aPressedElementCanBeRemoved() {
        let page: LayoutTestPage = Self.page(":active { background-color: red }")
        page.tab.press(Self.input(page, "press"))
        page.frame.js.run(script: "test", code: "var a = document.getElementById('a'); a.remove()")
        page.frame.render()
        page.tab.release(Self.input(page, "next"))
        page.frame.js.run(script: "test", code: "document.body.append(a)")
        page.frame.render()
        #expect(Self.styled(page) == "")
    }

    // MARK: - Helpers

    private static func page(_ rules: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "div, p { display: block } \(rules)")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }

    private static func input(_ page: LayoutTestPage, _ text: String) -> MouseInput {
        let point: Point = page.textPoint(text, offset: 0)
        return MouseInput(position: Point(x: point.x + 1, y: point.y))
    }

    private static func styled(_ page: LayoutTestPage) -> String {
        return ids.filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == red }).joined(separator: ",")
    }
}
