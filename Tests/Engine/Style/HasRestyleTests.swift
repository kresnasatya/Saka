import Testing

@testable import Engine
@testable import TestSupport

// Selectors 4 §4.5
@Suite(.serialized)
@MainActor
struct HasRestyleTests {
    nonisolated private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    private static let ids: [String] = ["box", "c", "p", "b", "q", "far"]
    private static let html: String = """
        <html><head></head><body><div id="box"><input id="c" type="checkbox"><p id="p">text <b id="b">bold</b></p></div><section id="s"><p id="q">other</p></section><p id="far">far</p></body></html>
        """

    @Test(arguments: [
        ("div:has(:checked) p", "c.click()", "p"), ("div:has(:checked) p", "c.click(); c.click()", ""), ("div:has(> .on) b", "p.className = 'on'", "b"), ("div:has(.on) > p > b", "b.className = 'on'", "b"),
        ("html:has(.on) section p", "p.className = 'on'", "q"), (":root:has(.on) #far", "p.className = 'on'", "far"), ("body:has(:checked) #far", "c.click()", "far"), ("body:not(:has(:checked)) #far", "c.click()", ""),
        (":is(div:has(:checked)) p", "c.click()", "p"), ("section:has(i) p", "s.append(document.createElement('i'))", "q"), ("section:has(i) p", "var i = document.createElement('i'); s.append(i); go(); i.remove()", ""),
        ("div:has(:checked) + section p", "c.click()", "q"), ("input:has(+ .on) ~ p b", "p.className = 'on'", "b"), ("div:has(+ .on) p", "s.className = 'on'", "p"), ("div:has(:disabled) p", "c.disabled = true", "p"),
        ("div:has(:checked) p", "c.checked = true; go(); s.append(p)", ""), ("section:has(:checked) p", "s.append(c); c.checked = true", "q"),
    ])
    func whatIsInsideFollows(selector: String, code: String, expected: String) {
        let page: LayoutTestPage = Self.page("\(selector) { background-color: red }")
        page.frame.js.engine.define("go", { () -> Void in MainActor.assumeIsolated({ page.frame.render() }) })
        page.frame.js.run(script: "test", code: code)
        page.frame.render()
        #expect(Self.styled(page) == expected)
    }

    @Test func hoverInsideIsNoticed() {
        let page: LayoutTestPage = Self.page("div:has(b:hover) p { background-color: red }")
        for (text, expected): (String, String) in [("bold", "p"), ("far", "")] {
            let point: Point = page.textPoint(text, offset: 0)
            page.tab.hover(x: point.x + 1, y: point.y)
            page.frame.render()
            page.frame.render()
            #expect(Self.styled(page) == expected)
        }
    }

    @Test func otherPartsOfThePageAreLeftAlone() throws {
        let page: LayoutTestPage = Self.page("div:has(:checked) p { background-color: red }")
        let far: NodeID = try #require(page.firstElement(id: "q")).ref.id
        let revision: UInt64 = page.frame.dom.styleRevision(of: far)
        page.frame.js.run(script: "test", code: "c.click()")
        page.frame.render()
        #expect(Self.styled(page) == "p")
        #expect(page.frame.dom.styleRevision(of: far) == revision)
    }

    // MARK: - Helpers

    private static func page(_ rules: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "div, section, p { display: block } \(rules)")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setup", code: "var [c, p, b, s] = ['c', 'p', 'b', 's'].map(function (id) { return document.getElementById(id); })")
        return page
    }

    private static func styled(_ page: LayoutTestPage) -> String {
        return ids.filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == red }).joined(separator: ",")
    }
}
