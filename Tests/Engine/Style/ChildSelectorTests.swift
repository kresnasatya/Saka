import Testing

@testable import Engine
@testable import TestSupport

// Selectors 4 §14.2
@Suite(.serialized)
@MainActor
struct ChildSelectorTests {
    nonisolated private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    nonisolated private static let blue: BrowserColor = BrowserColor(red: 0, green: 0, blue: 1)
    private static let html: String = """
        <html><body><ul id="u" class="menu"><li id="one"><a id="a1">x</a><ul id="sub"><li id="two"><a id="a2">y</a></li></ul></li></ul><div id="d"><section id="s"><div id="e"><p id="p">z</p></div></section></div></body></html>
        """

    // MARK: - Matching

    @Test(arguments: [
        (".menu > li", "one"), (".menu>li", "one"), (".menu >li", "one"), (".menu/**/>/**/li", "one"), (".menu li", "one,two"), ("ul > li", "one,two"), (".menu > li > a", "a1"), (".menu > li a", "a1,a2"),
        (".menu a", "a1,a2"), (".menu > a", ""), ("li > ul > li > a", "a2"), ("body > *", "u,d"), ("* > p", "p"), ("p > *", ""), ("html > body > div", "d"), ("body > div, .menu > li", "one,d"),
        ("div > section > div > p", "p"), ("div section > div > p", "p"), ("#d > p", ""), ("body > html", ""), ("li#one > a", "a1"), ("[class=menu] > li", "one"),
    ])
    func onlyChildrenMatch(selector: String, expected: String) {
        #expect(LayoutTestPage(html: Self.html, rules: "").found(selector) == expected)
    }

    // A parent that does not fit must not end the search: another element further up may fit.
    @Test(arguments: [
        ("#d > section p", "p"), ("#d > section > div p", "p"), ("body > div p", "p"), ("body > ul a", "a1,a2"), ("#u > li li", "two"), ("#u > li li > a", "a2"), ("body > div div > p", "p"),
        ("section > ul a", ""), ("body > li a", ""), ("#sub > li a", "a2"), ("html > body > ul li > a", "a1,a2"), ("#one > ul > li > a", "a2"), ("#u > ul li", ""),
    ])
    func eachAncestorIsTried(selector: String, expected: String) {
        #expect(LayoutTestPage(html: Self.html, rules: "").found(selector) == expected)
    }

    @Test(arguments: [
        ("li:not(.menu > li)", "two"), ("a:is(.menu > li > a, p > a)", "a1"), (":where(#s > div) > p", "p"), ("li:has(> ul)", "one"), ("body:has(> p)", ""), ("div:has(> p)", "e"), ("div:has(p)", "d,e"),
        ("div:has(> section)", "d"), ("ul:has(> li)", "u,sub"), ("ul:has(> li > a)", ""),
    ])
    func itWorksInsideOtherSelectors(selector: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "\(selector) { background-color: red }")
        let styled: [String] = ["u", "one", "a1", "sub", "two", "a2", "d", "s", "e", "p"].filter({ (id: String) -> Bool in
            page.firstElement(id: id)?.ref.style.computed.visual.background.color == Self.red
        })
        #expect(styled.joined(separator: ",") == expected)
    }

    @Test(arguments: [".menu >", "> li", ".menu > > li", ".menu > , li", ".menu > {", ".menu > )"])
    func aBrokenSelectorFindsNothing(selector: String) {
        #expect(LayoutTestPage(html: Self.html, rules: "").found(selector) == "")
    }

    // MARK: - Style sheets

    @Test func aRuleWithItCounts() throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "a { color: blue } .menu > li > a { color: red } p { color: blue }")
        #expect(try Self.color(page, "a1") == Self.red)
        #expect(try Self.color(page, "a2") == Self.blue)
        #expect(try Self.color(page, "p") == Self.blue)
    }

    @Test(arguments: ["> p", "div > ", "div > > p"])
    func aBrokenRuleIsDroppedAlone(selector: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "p { color: blue } \(selector) { color: red } p { font-size: 20px }")
        #expect(try Self.color(page, "p") == Self.blue)
    }

    // Selectors 4 §15: the combinator itself counts nothing.
    @Test func itDoesNotAddSpecificity() throws {
        #expect(try Self.color(LayoutTestPage(html: Self.html, rules: "div > p { color: red } div p { color: blue }"), "p") == Self.blue)
        #expect(try Self.color(LayoutTestPage(html: Self.html, rules: "#e > p { color: red } div p { color: blue }"), "p") == Self.red)
    }

    @Test func itWorksInAShadowTree() {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.attachShadow(to: page.node("d"), """
            <style>:host > b { color: rgb(1, 2, 3) } #d > i { color: rgb(1, 2, 3) } section > b { color: rgb(4, 5, 6) }</style><b id=top></b><i id=side></i><section><b id=deep></b></section>
            """)
        #expect(["top", "side", "deep"].map({ page.style("color", of: $0) }) == ["rgb(1, 2, 3)", "rgb(0, 0, 0)", "rgb(4, 5, 6)"])
    }

    // MARK: - Later changes

    @Test(arguments: [
        ([.className("on", of: "s")], red), ([.move("p", into: "s")], red), ([.className("on", of: "d")], blue), ([.className("on", of: "s"), .className("", of: "s")], blue),
        ([.className("on", of: "s"), .move("p", into: "s"), .move("p", into: "d")], blue), ([.className("on", of: "e")], red), ([.className("on", of: "e"), .add("b", into: "e"), .move("p", into: "b")], blue),
    ] as [([PageEdit], BrowserColor)])
    func aChangeIsNoticed(edits: [PageEdit], expected: BrowserColor) throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "p { color: blue } .on > div > p, section > p, .on > p { color: red }")
        #expect(try Self.color(page, "p") == Self.blue)
        page.apply([edits])
        #expect(try Self.color(page, "p") == expected)
    }

    @Test func hoveringTheParentIsNoticed() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=\"d\">text<p id=\"p\">x</p><section><b id=\"b\">y</b></section></div>", rules: "div:hover > p { color: red } div:hover > b { color: red }")
        let point: Point = page.textPoint("text", offset: 0)
        page.tab.hover(x: point.x + 1, y: point.y)
        page.frame.render()
        page.frame.render()
        #expect(try Self.color(page, "p") == Self.red)
        #expect(try Self.color(page, "b") != Self.red)
    }

    // MARK: - Helpers

    private static func color(_ page: LayoutTestPage, _ id: String) throws -> BrowserColor {
        return try #require(page.firstElement(id: id)).style.computed.text.color
    }
}
