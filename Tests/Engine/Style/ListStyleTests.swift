import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ListStyleTests {
    private static func page(_ html: String, _ css: String = "") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser(css).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        return page
    }

    // CSS Lists 3 §3.4 to §3.6
    @Test(arguments: [
        ("list-style-type: square", "square", "outside"), ("list-style-type: SQUARE", "square", "outside"), ("list-style-type: none", "none", "outside"), ("list-style-type: upper-roman", "upper-roman", "outside"), ("list-style-type: square; list-style-type: nonsense", "square", "outside"), ("list-style-position: inside", "disc", "inside"),
        ("list-style: none", "none", "outside"), ("list-style: circle", "circle", "outside"), ("list-style: inside decimal", "decimal", "inside"), ("list-style: inside", "disc", "inside"), ("list-style: none none", "none", "outside"), ("list-style: none disc", "disc", "outside"), ("list-style: none inside", "none", "inside"), ("list-style: url(a.png)", "disc", "outside"), ("list-style: none url(a.png)", "none", "outside"), ("list-style: url(a.png) square", "square", "outside"),
        ("list-style: square; list-style: circle circle", "square", "outside"), ("list-style: square; list-style: inside outside", "square", "outside"), ("list-style: square; list-style: none none none", "square", "outside"), ("list-style: square; list-style: none none disc", "square", "outside"), ("list-style: square; list-style: red", "square", "outside"), ("list-style: square; list-style:", "square", "outside"),
        ("list-style: square; list-style: unset", "disc", "outside"), ("--l: none; list-style: var(--l)", "none", "outside"), ("--l: circle; list-style-type: var(--l)", "circle", "outside"),
    ])
    func theValuesAreRead(css: String, type: String, position: String) {
        let page: LayoutTestPage = Self.page("<div id=x></div>", "#x { \(css) }")
        #expect(page.style("list-style-type") == type)
        #expect(page.style("list-style-position") == position)
    }

    @Test func theItemsInheritFromTheirList() {
        let page: LayoutTestPage = Self.page("<ul id=u><li id=a>x<li id=b>y</ul>", "#u { list-style: none } #b { list-style-type: square }")
        #expect(page.style("list-style-type", of: "a") == "none")
        #expect(page.style("list-style-type", of: "b") == "square")
    }

    // MARK: - Lists of HTML

    // HTML §15.3.7
    @Test(arguments: [
        ("<ul id=x></ul>", "disc"), ("<menu id=x></menu>", "disc"), ("<ol id=x></ol>", "decimal"), ("<ul><li><ul id=x></ul></ul>", "circle"), ("<ol><li><ul id=x></ul></ol>", "circle"), ("<ul><li><ul><li><ul id=x></ul></ul></ul>", "square"), ("<ul><li><ul><li><ul><li><ul id=x></ul></ul></ul></ul>", "square"), ("<ul><li><ol id=x></ol></ul>", "decimal"),
        ("<ol id=x type=1></ol>", "decimal"), ("<ol id=x type=a></ol>", "lower-alpha"), ("<ol id=x type=A></ol>", "upper-alpha"), ("<ol id=x type=i></ol>", "lower-roman"), ("<ol id=x type=I></ol>", "upper-roman"), ("<ol id=x type=z></ol>", "decimal"), ("<ul id=x type=SQUARE></ul>", "square"), ("<ul id=x type=none></ul>", "none"), ("<ul><li id=x type=circle></ul>", "circle"), ("<ol><li id=x type=a></ol>", "lower-alpha"),
    ])
    func eachListHasItsMarkers(html: String, type: String) {
        #expect(Self.page(html).style("list-style-type") == type)
    }

    @Test func thePageDecidesOverTheAttribute() {
        #expect(Self.page("<ol id=x type=a><li id=a>x</ol>", "ol { list-style-type: none }").style("list-style-type", of: "a") == "none")
    }

    // HTML §15.3.7: the space for the markers is at the start of the text.
    @Test(arguments: [
        ("<ul id=x></ul>", "", "40px 0px"), ("<ol id=x></ol>", "", "40px 0px"), ("<ul id=x dir=rtl></ul>", "", "0px 40px"), ("<div dir=rtl><ul id=x></ul></div>", "", "0px 40px"), ("<div dir=rtl><ul id=x dir=ltr></ul></div>", "", "40px 0px"), ("<div id=d><ul id=x></ul></div>", "#d { direction: rtl }", "0px 40px"),
        ("<ul id=x></ul>", "ul { padding: 0 }", "0px 0px"), ("<ul id=x></ul>", "ul { padding-left: 7px }", "7px 0px"), ("<ul id=x></ul>", "* { padding: 0 }", "0px 0px"), ("<div><li id=x></li></div>", "", "0px 0px"),
    ])
    func aListHasSpaceForItsMarkers(html: String, css: String, padding: String) {
        let page: LayoutTestPage = Self.page(html, css)
        #expect("\(page.style("padding-left")) \(page.style("padding-right"))" == padding)
    }

    // HTML §15.3.7: a list inside of a list has no margin.
    @Test(arguments: [("<ul id=x></ul>", "16px 16px"), ("<menu id=x></menu>", "16px 16px"), ("<ul><li><ol id=x></ol></li></ul>", "0px 0px"), ("<menu><li><div><ul id=x></ul></div></li></menu>", "0px 0px")])
    func aListHasAMargin(html: String, margin: String) {
        let page: LayoutTestPage = Self.page(html)
        #expect("\(page.style("margin-top")) \(page.style("margin-bottom"))" == margin)
    }

    @Test func theSpaceFollowsTheDirection() {
        let page: LayoutTestPage = Self.page("<div id=d><section><ul id=x><li>x</ul></section></div>")
        #expect(page.style("padding-right") == "0px")
        page.apply([[.attribute("style", of: "d", to: "direction: rtl")]])
        #expect(page.style("padding-right") == "40px")
        page.apply([[.attribute("style", of: "d", to: "")]])
        #expect(page.style("padding-right") == "0px")
    }

    // MARK: - Support

    // CSS Conditional 3 §6.1
    @Test(arguments: [("list-style-type: none", true), ("list-style: none", true), ("list-style: square outside", true), ("list-style-position: outside", true), ("list-style-type: lower-roman", true), ("display: list-item", true), ("list-style-position: inside", false), ("list-style: inside", false), ("list-style-image: url(a.png)", false), ("list-style: url(a.png)", false), ("list-style-type: nonsense", false)])
    func onlyWhatWorksIsClaimed(declaration: String, isSupported: Bool) {
        #expect(CSSParser("@supports (\(declaration)) { p { color: red } }").parse().rules.isEmpty != isSupported)
    }
}
