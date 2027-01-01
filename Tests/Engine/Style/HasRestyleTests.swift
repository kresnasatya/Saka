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
        ("div:has(:checked) p", [[.check("c", true)]], "p"), ("div:has(:checked) p", [[.check("c", true), .check("c", false)]], ""), ("div:has(> .on) b", [[.className("on", of: "p")]], "b"), ("div:has(.on) > p > b", [[.className("on", of: "b")]], "b"),
        ("html:has(.on) section p", [[.className("on", of: "p")]], "q"), (":root:has(.on) #far", [[.className("on", of: "p")]], "far"), ("body:has(:checked) #far", [[.check("c", true)]], "far"), ("body:not(:has(:checked)) #far", [[.check("c", true)]], ""),
        (":is(div:has(:checked)) p", [[.check("c", true)]], "p"), ("section:has(i) p", [[.add("i", into: "s")]], "q"), ("section:has(i) p", [[.add("i", into: "s")], [.remove("i")]], ""),
        ("div:has(:checked) + section p", [[.check("c", true)]], "q"), ("input:has(+ .on) ~ p b", [[.className("on", of: "p")]], "b"), ("div:has(+ .on) p", [[.className("on", of: "s")]], "p"), ("div:has(:disabled) p", [[.attribute("disabled", of: "c", to: "")]], "p"),
        ("div:has(:checked) p", [[.check("c", true)], [.move("p", into: "s")]], ""), ("section:has(:checked) p", [[.move("c", into: "s"), .check("c", true)]], "q"),
    ] as [(String, [[PageEdit]], String)])
    func whatIsInsideFollows(selector: String, steps: [[PageEdit]], expected: String) {
        let page: LayoutTestPage = Self.page("\(selector) { background-color: red }")
        page.apply(steps)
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
        page.apply([[.check("c", true)]])
        #expect(Self.styled(page) == "p")
        #expect(page.frame.dom.styleRevision(of: far) == revision)
    }

    // MARK: - Helpers

    private static func page(_ rules: String) -> LayoutTestPage {
        return LayoutTestPage(html: html, rules: "div, section, p { display: block } \(rules)")
    }

    private static func styled(_ page: LayoutTestPage) -> String {
        return ids.filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == red }).joined(separator: ",")
    }
}
