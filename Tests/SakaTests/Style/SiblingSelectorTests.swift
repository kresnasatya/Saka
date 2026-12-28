import Testing

@testable import Engine
@testable import TestSupport

// Selectors 4 §14.3 and §14.4
@Suite(.serialized)
@MainActor
struct SiblingSelectorTests {
    nonisolated private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    nonisolated private static let ids: [String] = ["h", "a", "b", "c", "d", "box", "x", "y", "z", "end"]
    private static let html: String = """
        <html><head></head><body><h1 id="h">t</h1>text<p id="a" class="k">1</p> <!-- c --> <p id="b">2</p><p id="c" class="k">3</p><p id="d">4</p><div id="box"><i id="x">5</i><b id="y">6</b><b id="z">7</b></div><p id="end">8</p></body></html>
        """

    // MARK: - Matching

    @Test(arguments: [
        ("h1 + p", "a"), ("h1+p", "a"), ("h1 ~ p", "a,b,c,d,end"), ("h1~p", "a,b,c,d,end"), (".k + p", "b,d"), (".k ~ p", "b,c,d,end"), ("p + p", "b,c,d"), ("p + p + p", "c,d"), ("p + h1", ""), ("p ~ h1", ""),
        ("#c + #d", "d"), ("#a + #c", ""), ("#a ~ #c", "c"), ("i + b", "y"), ("i ~ b", "y,z"), ("p + div > b", "y,z"), ("p ~ div b", "y,z"), ("h1 ~ div > i + b", "y"), ("* + *", "BODY,a,b,c,d,box,y,z,end"),
        ("body + *", ""), ("head ~ body > h1", "h"), ("html + *", ""), ("p + p, i + b", "b,c,d,y"),
    ])
    func siblingsMatch(selector: String, expected: String) {
        #expect(Self.found(selector) == expected)
    }

    // The nearest fitting sibling or ancestor is not always the right one.
    @Test(arguments: [
        ("h1 + p ~ p", "b,c,d,end"), ("#a + p ~ p", "c,d,end"), ("#a + p ~ p + p", "d"), ("h1 + .k ~ .k + p", "d"), ("#b + .k ~ p", "d,end"), ("h1 ~ #c + p", "d"), ("#z + p ~ p", ""),
        ("body > h1 ~ p", "a,b,c,d,end"), ("div > h1 ~ p", ""), ("body > #a + p ~ div b", "y,z"), ("#d + div b + b", "z"), ("#a + div b", ""), ("html > body #a ~ div > i ~ b + b", "z"),
    ])
    func eachSiblingIsTried(selector: String, expected: String) {
        #expect(Self.found(selector) == expected)
    }

    // One failed parent must send the search to a higher ancestor, with its own siblings.
    @Test func aHigherAncestorIsTried() {
        let html: String = "<main id=\"m\"><em></em><div id=\"o\"><div id=\"n\"><p id=\"p\">x</p></div></div></main>"
        #expect(Self.value("document.querySelectorAll('em + div p').length", html: html) == "1")
        #expect(Self.value("document.querySelectorAll('em ~ div > div p').length", html: html) == "1")
        #expect(Self.value("document.querySelectorAll('em + div > p').length", html: html) == "0")
        #expect(Self.value("document.querySelectorAll('main > em + div p').length", html: html) == "1")
    }

    @Test(arguments: [
        ("p:not(p + p)", "a,end"), (":is(h1 + p, i ~ b)", "a,y,z"), ("p:has(+ div)", "d"), ("p:has(~ div)", "a,b,c,d"), ("h1:has(+ .k)", "h"), ("p:has(+ h1)", ""), ("div:has(i + b)", "box"), ("div:has(b + i)", ""),
        ("p:has(+ div) + div", "box"), (":where(.k) + p", "b,d"), ("p:has(+ p + div)", ""),
    ])
    func itWorksInsideOtherSelectors(selector: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "\(selector) { background-color: red }")
        #expect(Self.styled(page) == expected)
    }

    @Test(arguments: ["p +", "p ~", "+ p", "~ p", "p + + p", "p ~ > p", "p > + p", "p +, p", "p ~ )"])
    func aBrokenSelectorFindsNothing(selector: String) {
        #expect(Self.found(selector) == "")
    }

    // MARK: - Style sheets

    @Test func aBrokenRuleIsDroppedAlone() {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "p + { background-color: red } + p { background-color: red } i ~ ~ b { background-color: red } i + b { background-color: red }")
        #expect(Self.styled(page) == "y")
    }

    // Selectors 4 §15
    @Test func itDoesNotAddSpecificity() {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "h1 + p { background-color: red } h1 ~ p { background-color: blue } i ~ b { background-color: blue } i + b { background-color: red }")
        #expect(Self.styled(page) == "y")
    }

    @Test func itWorksInAShadowTree() {
        #expect(Self.value("""
            var root = document.getElementById('box').attachShadow({ mode: 'open' });
            root.innerHTML = '<style>:host > u + b { color: rgb(1, 2, 3) } p + b { color: rgb(9, 9, 9) } h1 ~ b { color: rgb(9, 9, 9) }</style><u></u><b></b><b></b>';
            Array.from(root.querySelectorAll('b')).map(function (e) { return getComputedStyle(e).color; }).join('|')
        """) == "rgb(1, 2, 3)|rgb(0, 0, 0)")
    }

    // MARK: - Later changes

    @Test(arguments: [
        ("a.className = 'on'", "b"), ("c.className = 'on'", "d"), ("d.className = 'on'", "box"), ("a.className = 'on'; a.className = ''", ""), ("a.className = 'on'; b.remove()", "c"),
        ("a.className = 'on'; body.insertBefore(d, b)", "d"), ("a.className = 'on'; body.append(a)", ""), ("a.className = 'on'; body.insertBefore(document.createTextNode('t'), b)", "b"),
        ("a.className = 'on'; body.insertBefore(document.createElement('hr'), b)", ""), ("a.className = 'on'; a.after(c)", "c"), ("x.className = 'on'; box.append(x)", ""), ("x.className = 'on'; box.innerHTML = ''", ""),
    ])
    func aChangeToTheNextSiblingIsNoticed(code: String, expected: String) {
        #expect(Self.after([code], rules: ".on + * { background-color: red }") == expected)
    }

    @Test(arguments: [
        (["a.className = 'on'"], "b,c,d,box,end"), (["d.className = 'on'"], "box,end"), (["a.className = 'on'", "a.className = ''"], ""), (["a.className = 'on'", "a.remove()"], ""), (["c.className = 'on'", "body.insertBefore(c, a)"], "a,b,d,box,end"),
        (["end.className = 'on'", "body.insertBefore(b, null)"], "b"), (["x.className = 'on'", "body.insertBefore(x, d)"], "d,box,end"), (["c.className = 'on'", "body.append(a)"], "a,d,box,end"),
        (["var n = document.createElement('p'); n.className = 'on'; body.insertBefore(n, d)", "n.className = ''"], ""), (["var n = document.createElement('p'); n.className = 'on'; body.insertBefore(n, d)"], "d,box,end"),
    ])
    func aChangeToLaterSiblingsIsNoticed(steps: [String], expected: String) {
        #expect(Self.after(steps, rules: ".on ~ * { background-color: red }") == expected)
    }

    @Test(arguments: [
        (["a.className = 'on'"], ".on + p + p", "c"), (["a.className = 'on'", "b.remove()"], ".on + p + p", "d"), (["c.className = 'on'"], ".on ~ div b", "y,z"), (["d.className = 'on'"], ".on + div > i + b", "y"),
        (["a.className = 'on'"], "p:not(.on + p)", "a,c,d,end"), (["a.className = 'on'"], ":is(.on + p, .q)", "b"), (["body.className = 'on'"], ".on h1 + p", "a"), (["d.className = 'on'"], "p:has(+ .on)", "c"),
        (["d.className = 'on'", "d.className = ''"], "p:has(+ .on)", ""), (["y.className = 'on'"], "div:has(.on) + p", "end"), (["d.className = 'on'", "d.remove()"], "p:has(~ .on)", ""),
    ])
    func aChangeReachesOtherForms(steps: [String], selector: String, expected: String) {
        #expect(Self.after(steps, rules: "\(selector) { background-color: red }") == expected)
    }

    @Test func aChangeIsNoticedAfterRemovedNodesAreFreed() {
        let page: LayoutTestPage = Self.scripted(rules: ".on ~ p { background-color: red }")
        Self.run("a.className = 'on'; document.createElement('s');", on: page)
        page.frame.runAnimationFrame()
        let live: Int = page.frame.dom.liveCount
        page.frame.releaseRemovedNodes(keeping: [])
        #expect(page.frame.dom.liveCount < live)
        #expect(Self.styled(page) == "b,c,d,end")
        Self.run("a.className = ''", on: page)
        page.frame.render()
        #expect(Self.styled(page) == "")
    }

    @Test func hoveringASiblingIsNoticed() {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "h1:hover + p { background-color: red } h1:hover ~ div b { background-color: red }")
        let over: Point = page.textPoint("t", offset: 0)
        page.tab.hover(x: over.x + 1, y: over.y)
        page.frame.render()
        page.frame.render()
        #expect(Self.styled(page) == "a,y,z")
        let away: Point = page.textPoint("8", offset: 0)
        page.tab.hover(x: away.x + 1, y: away.y)
        page.frame.render()
        page.frame.render()
        #expect(Self.styled(page) == "")
    }

    @Test func anUnrelatedChangeLeavesSiblingsAlone() throws {
        let page: LayoutTestPage = Self.scripted(rules: ".on ~ p { background-color: red }")
        let end: ElementRef = try #require(page.firstElement(id: "end"))
        Self.run("a.className = 'other'; a.title = 'x'", on: page)
        page.frame.render()
        let revision: UInt64 = page.frame.dom.styleRevision(of: end.ref.id)
        Self.run("a.className = 'more'", on: page)
        page.frame.render()
        #expect(page.frame.dom.styleRevision(of: end.ref.id) == revision)
    }

    // MARK: - Helpers

    private static func after(_ steps: [String], rules: String) -> String {
        let page: LayoutTestPage = scripted(rules: rules)
        for step: String in steps {
            run(step, on: page)
            page.frame.render()
        }
        return styled(page)
    }

    private static func scripted(rules: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        run("var body = document.body, " + ids.map({ "\($0) = document.getElementById('\($0)')" }).joined(separator: ", "), on: page)
        return page
    }

    private static func run(_ code: String, on page: LayoutTestPage) {
        page.frame.js.run(script: "test", code: code)
    }

    private static func styled(_ page: LayoutTestPage) -> String {
        return ids.filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == red }).joined(separator: ",")
    }

    private static func found(_ selector: String) -> String? {
        return value("Array.from(document.querySelectorAll('\(selector)')).map(function (e) { return e.id || e.tagName; }).join()")
    }

    private static func value(_ code: String, html: String = html) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        return withExtendedLifetime(page, {
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
