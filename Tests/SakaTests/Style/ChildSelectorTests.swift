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
        #expect(Self.found(selector) == expected)
    }

    // A parent that does not fit must not end the search: another element further up may fit.
    @Test(arguments: [
        ("#d > section p", "p"), ("#d > section > div p", "p"), ("body > div p", "p"), ("body > ul a", "a1,a2"), ("#u > li li", "two"), ("#u > li li > a", "a2"), ("body > div div > p", "p"),
        ("section > ul a", ""), ("body > li a", ""), ("#sub > li a", "a2"), ("html > body > ul li > a", "a1,a2"), ("#one > ul > li > a", "a2"), ("#u > ul li", ""),
    ])
    func eachAncestorIsTried(selector: String, expected: String) {
        #expect(Self.found(selector) == expected)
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
        #expect(Self.found(selector) == "")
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
        #expect(Self.value("""
            var host = document.getElementById('d'), root = host.attachShadow({ mode: 'open' });
            root.innerHTML = '<style>:host > b { color: rgb(1, 2, 3) } #d > i { color: rgb(1, 2, 3) } section > b { color: rgb(4, 5, 6) }</style><b></b><i></i><section><b></b></section>';
            [root.querySelector('b'), root.querySelector('i'), root.querySelector('section b')].map(function (e) { return getComputedStyle(e).color; }).join('|')
        """) == "rgb(1, 2, 3)|rgb(0, 0, 0)|rgb(4, 5, 6)")
    }

    // MARK: - Later changes

    @Test(arguments: [
        ("s.className = 'on'", red), ("s.append(p)", red), ("d.className = 'on'", blue), ("s.className = 'on'; s.className = ''", blue), ("s.className = 'on'; s.append(p); d.append(p)", blue),
        ("e.className = 'on'", red), ("e.className = 'on'; var b = document.createElement('b'); e.append(b); b.append(p)", blue),
    ])
    func aChangeIsNoticed(code: String, expected: BrowserColor) throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "p { color: blue } .on > div > p, section > p, .on > p { color: red }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        #expect(try Self.color(page, "p") == Self.blue)
        page.frame.js.run(script: "test", code: "var [s, e, d, p] = ['s', 'e', 'd', 'p'].map(function (id) { return document.getElementById(id); }); \(code)")
        page.frame.render()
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

    // MARK: - Scripts

    @Test(arguments: [
        ("[document.body.matches('html > body'), document.getElementById('two').matches('.menu > li')].join()", "true,false"), ("document.getElementById('a2').closest('ul > li').id", "two"),
        ("document.getElementById('a2').closest('.menu > li').id", "one"), ("Array.from(document.getElementById('one').querySelectorAll('.menu > li > a')).map(function (e) { return e.id; }).join()", "a1"),
        ("var o = new DOMParser().parseFromString('<div><p>x</p></div><p>y</p>', 'text/html'); [o.querySelectorAll('body > p').length, o.querySelectorAll('* > html').length].join()", "1,0"),
    ])
    func scriptsCanUseIt(code: String, expected: String) {
        #expect(Self.value(code) == expected)
    }

    // MARK: - Helpers

    private static func found(_ selector: String) -> String? {
        return value("Array.from(document.querySelectorAll('\(selector)')).map(function (e) { return e.id || e.tagName; }).join()")
    }

    private static func value(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        return withExtendedLifetime(page, {
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }

    private static func color(_ page: LayoutTestPage, _ id: String) throws -> BrowserColor {
        return try #require(page.firstElement(id: id)).style.computed.text.color
    }
}
