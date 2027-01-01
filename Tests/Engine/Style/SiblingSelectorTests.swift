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
        #expect(LayoutTestPage(html: Self.html, rules: "").found(selector) == expected)
    }

    // The nearest fitting sibling or ancestor is not always the right one.
    @Test(arguments: [
        ("h1 + p ~ p", "b,c,d,end"), ("#a + p ~ p", "c,d,end"), ("#a + p ~ p + p", "d"), ("h1 + .k ~ .k + p", "d"), ("#b + .k ~ p", "d,end"), ("h1 ~ #c + p", "d"), ("#z + p ~ p", ""),
        ("body > h1 ~ p", "a,b,c,d,end"), ("div > h1 ~ p", ""), ("body > #a + p ~ div b", "y,z"), ("#d + div b + b", "z"), ("#a + div b", ""), ("html > body #a ~ div > i ~ b + b", "z"),
    ])
    func eachSiblingIsTried(selector: String, expected: String) {
        #expect(LayoutTestPage(html: Self.html, rules: "").found(selector) == expected)
    }

    // One failed parent must send the search to a higher ancestor, with its own siblings.
    @Test func aHigherAncestorIsTried() {
        let page: LayoutTestPage = LayoutTestPage(html: "<main id=\"m\"><em></em><div id=\"o\"><div id=\"n\"><p id=\"p\">x</p></div></div></main>", rules: "")
        #expect(page.found("em + div p") == "p")
        #expect(page.found("em ~ div > div p") == "p")
        #expect(page.found("em + div > p") == "")
        #expect(page.found("main > em + div p") == "p")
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
        #expect(LayoutTestPage(html: Self.html, rules: "").found(selector) == "")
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
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.attachShadow(to: page.node("box"), """
            <style>:host > u + b { color: rgb(1, 2, 3) } p + b { color: rgb(9, 9, 9) } h1 ~ b { color: rgb(9, 9, 9) }</style><u></u><b id=near></b><b id=later></b>
            """)
        #expect(page.style("color", of: "near") == "rgb(1, 2, 3)")
        #expect(page.style("color", of: "later") == "rgb(0, 0, 0)")
    }

    // MARK: - Later changes

    @Test(arguments: [
        ([.className("on", of: "a")], "b"), ([.className("on", of: "c")], "d"), ([.className("on", of: "d")], "box"), ([.className("on", of: "a"), .className("", of: "a")], ""), ([.className("on", of: "a"), .remove("b")], "c"),
        ([.className("on", of: "a"), .move("d", into: "body", before: "b")], "d"), ([.className("on", of: "a"), .move("a", into: "body")], ""), ([.className("on", of: "a"), .addText("t", into: "body", before: "b")], "b"),
        ([.className("on", of: "a"), .add("hr", into: "body", before: "b")], ""), ([.className("on", of: "a"), .move("c", into: "body", before: "b")], "c"), ([.className("on", of: "x"), .move("x", into: "box")], ""), ([.className("on", of: "x"), .empty("box")], ""),
    ] as [([PageEdit], String)])
    func aChangeToTheNextSiblingIsNoticed(edits: [PageEdit], expected: String) {
        #expect(Self.after([edits], rules: ".on + * { background-color: red }") == expected)
    }

    @Test(arguments: [
        ([[.className("on", of: "a")]], "b,c,d,box,end"), ([[.className("on", of: "d")]], "box,end"), ([[.className("on", of: "a")], [.className("", of: "a")]], ""), ([[.className("on", of: "a")], [.remove("a")]], ""), ([[.className("on", of: "c")], [.move("c", into: "body", before: "a")]], "a,b,d,box,end"),
        ([[.className("on", of: "end")], [.move("b", into: "body")]], "b"), ([[.className("on", of: "x")], [.move("x", into: "body", before: "d")]], "d,box,end"), ([[.className("on", of: "c")], [.move("a", into: "body")]], "a,d,box,end"),
        ([[.add("p", ["id": "n", "class": "on"], into: "body", before: "d")], [.className("", of: "n")]], ""), ([[.add("p", ["id": "n", "class": "on"], into: "body", before: "d")]], "d,box,end"),
    ] as [([[PageEdit]], String)])
    func aChangeToLaterSiblingsIsNoticed(steps: [[PageEdit]], expected: String) {
        #expect(Self.after(steps, rules: ".on ~ * { background-color: red }") == expected)
    }

    @Test(arguments: [
        ([[.className("on", of: "a")]], ".on + p + p", "c"), ([[.className("on", of: "a")], [.remove("b")]], ".on + p + p", "d"), ([[.className("on", of: "c")]], ".on ~ div b", "y,z"), ([[.className("on", of: "d")]], ".on + div > i + b", "y"),
        ([[.className("on", of: "a")]], "p:not(.on + p)", "a,c,d,end"), ([[.className("on", of: "a")]], ":is(.on + p, .q)", "b"), ([[.className("on", of: "body")]], ".on h1 + p", "a"), ([[.className("on", of: "d")]], "p:has(+ .on)", "c"),
        ([[.className("on", of: "d")], [.className("", of: "d")]], "p:has(+ .on)", ""), ([[.className("on", of: "y")]], "div:has(.on) + p", "end"), ([[.className("on", of: "d")], [.remove("d")]], "p:has(~ .on)", ""),
    ] as [([[PageEdit]], String, String)])
    func aChangeReachesOtherForms(steps: [[PageEdit]], selector: String, expected: String) {
        #expect(Self.after(steps, rules: "\(selector) { background-color: red }") == expected)
    }

    @Test func aChangeIsNoticedAfterRemovedNodesAreFreed() {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: ".on ~ p { background-color: red }")
        _ = page.frame.dom.createElement(tag: "s", attributes: [:])
        page.apply([[.className("on", of: "a")]])
        let live: Int = page.frame.dom.liveCount
        page.frame.releaseRemovedNodes(keeping: [])
        #expect(page.frame.dom.liveCount < live)
        #expect(Self.styled(page) == "b,c,d,end")
        page.apply([[.className("", of: "a")]])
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
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: ".on ~ p { background-color: red }")
        let end: ElementRef = try #require(page.firstElement(id: "end"))
        page.apply([[.className("other", of: "a"), .attribute("title", of: "a", to: "x")]])
        let revision: UInt64 = page.frame.dom.styleRevision(of: end.ref.id)
        page.apply([[.className("more", of: "a")]])
        #expect(page.frame.dom.styleRevision(of: end.ref.id) == revision)
    }

    // MARK: - Helpers

    private static func after(_ steps: [[PageEdit]], rules: String) -> String {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: rules)
        page.apply(steps)
        return styled(page)
    }

    private static func styled(_ page: LayoutTestPage) -> String {
        return ids.filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == red }).joined(separator: ",")
    }
}
