import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ListStyleTests {
    private static func evaluate(_ html: String, _ css: String = "", _ script: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser(css).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        return withExtendedLifetime(page, { js.evaluate("function $(id) { return document.getElementById(id); } function get(id, name) { return getComputedStyle($(id)).getPropertyValue(name); } String(\(script))") })
    }

    // CSS Lists 3 §3.4 to §3.6
    @Test(arguments: [
        ("list-style-type: square", "square", "outside"), ("list-style-type: SQUARE", "square", "outside"), ("list-style-type: none", "none", "outside"), ("list-style-type: upper-roman", "upper-roman", "outside"), ("list-style-type: square; list-style-type: nonsense", "square", "outside"), ("list-style-position: inside", "disc", "inside"),
        ("list-style: none", "none", "outside"), ("list-style: circle", "circle", "outside"), ("list-style: inside decimal", "decimal", "inside"), ("list-style: inside", "disc", "inside"), ("list-style: none none", "none", "outside"), ("list-style: none disc", "disc", "outside"), ("list-style: none inside", "none", "inside"), ("list-style: url(a.png)", "disc", "outside"), ("list-style: none url(a.png)", "none", "outside"), ("list-style: url(a.png) square", "square", "outside"),
        ("list-style: square; list-style: circle circle", "square", "outside"), ("list-style: square; list-style: inside outside", "square", "outside"), ("list-style: square; list-style: none none none", "square", "outside"), ("list-style: square; list-style: none none disc", "square", "outside"), ("list-style: square; list-style: red", "square", "outside"), ("list-style: square; list-style:", "square", "outside"),
        ("list-style: square; list-style: unset", "disc", "outside"), ("--l: none; list-style: var(--l)", "none", "outside"), ("--l: circle; list-style-type: var(--l)", "circle", "outside"),
    ])
    func theValuesAreRead(css: String, type: String, position: String) {
        #expect(Self.evaluate("<div id=x></div>", "#x { \(css) }", "get('x', 'list-style-type') + ' ' + get('x', 'list-style-position')") == "\(type) \(position)")
    }

    @Test func theItemsInheritFromTheirList() {
        #expect(Self.evaluate("<ul id=u><li id=a>x<li id=b>y</ul>", "#u { list-style: none } #b { list-style-type: square }", "[get('a', 'list-style-type'), get('b', 'list-style-type')]") == "none,square")
    }

    @Test func scriptsReadAndWriteThem() {
        #expect(Self.evaluate("<ul id=u><li id=a>x</ul>", "", """
            (function () { var s = $('u').style; s.listStyle = 'none'; var out = [s.listStyleType, s.listStyle, get('a', 'list-style-type'), get('a', 'list-style')];
            s.listStyleType = 'square'; s.listStyleType = 'nonsense'; out.push(get('a', 'list-style-type'), getComputedStyle($('a')).display); s.listStyle = ''; out.push(get('a', 'list-style-type')); return out.join('|'); })()
            """) == "none|outside none|none|outside none|square|list-item|disc")
    }

    // MARK: - Lists of HTML

    // HTML §15.3.7
    @Test(arguments: [
        ("<ul id=x></ul>", "disc"), ("<menu id=x></menu>", "disc"), ("<ol id=x></ol>", "decimal"), ("<ul><li><ul id=x></ul></ul>", "circle"), ("<ol><li><ul id=x></ul></ol>", "circle"), ("<ul><li><ul><li><ul id=x></ul></ul></ul>", "square"), ("<ul><li><ul><li><ul><li><ul id=x></ul></ul></ul></ul>", "square"), ("<ul><li><ol id=x></ol></ul>", "decimal"),
        ("<ol id=x type=1></ol>", "decimal"), ("<ol id=x type=a></ol>", "lower-alpha"), ("<ol id=x type=A></ol>", "upper-alpha"), ("<ol id=x type=i></ol>", "lower-roman"), ("<ol id=x type=I></ol>", "upper-roman"), ("<ol id=x type=z></ol>", "decimal"), ("<ul id=x type=SQUARE></ul>", "square"), ("<ul id=x type=none></ul>", "none"), ("<ul><li id=x type=circle></ul>", "circle"), ("<ol><li id=x type=a></ol>", "lower-alpha"),
    ])
    func eachListHasItsMarkers(html: String, type: String) {
        #expect(Self.evaluate(html, "", "get('x', 'list-style-type')") == type)
    }

    @Test func thePageDecidesOverTheAttribute() {
        #expect(Self.evaluate("<ol id=x type=a><li id=a>x</ol>", "ol { list-style-type: none }", "get('a', 'list-style-type')") == "none")
    }

    // HTML §15.3.7: the space for the markers is at the start of the text.
    @Test(arguments: [
        ("<ul id=x></ul>", "", "40px 0px"), ("<ol id=x></ol>", "", "40px 0px"), ("<ul id=x dir=rtl></ul>", "", "0px 40px"), ("<div dir=rtl><ul id=x></ul></div>", "", "0px 40px"), ("<div dir=rtl><ul id=x dir=ltr></ul></div>", "", "40px 0px"), ("<div id=d><ul id=x></ul></div>", "#d { direction: rtl }", "0px 40px"),
        ("<ul id=x></ul>", "ul { padding: 0 }", "0px 0px"), ("<ul id=x></ul>", "ul { padding-left: 7px }", "7px 0px"), ("<ul id=x></ul>", "* { padding: 0 }", "0px 0px"), ("<div><li id=x></li></div>", "", "0px 0px"),
    ])
    func aListHasSpaceForItsMarkers(html: String, css: String, padding: String) {
        #expect(Self.evaluate(html, css, "get('x', 'padding-left') + ' ' + get('x', 'padding-right')") == padding)
    }

    // HTML §15.3.7: a list inside of a list has no margin.
    @Test(arguments: [("<ul id=x></ul>", "16px 16px"), ("<menu id=x></menu>", "16px 16px"), ("<ul><li><ol id=x></ol></li></ul>", "0px 0px"), ("<menu><li><div><ul id=x></ul></div></li></menu>", "0px 0px")])
    func aListHasAMargin(html: String, margin: String) {
        #expect(Self.evaluate(html, "", "get('x', 'margin-top') + ' ' + get('x', 'margin-bottom')") == margin)
    }

    @Test func theSpaceFollowsTheDirection() {
        #expect(Self.evaluate("<div id=d><section><ul id=x><li>x</ul></section></div>", "", "(function () { var out = [get('x', 'padding-right')]; $('d').style.direction = 'rtl'; out.push(get('x', 'padding-right')); $('d').style.direction = ''; out.push(get('x', 'padding-right')); return out.join(); })()") == "0px,40px,0px")
    }

    // MARK: - Support

    // CSS Conditional 3 §6.1
    @Test(arguments: [("list-style-type: none", true), ("list-style: none", true), ("list-style: square outside", true), ("list-style-position: outside", true), ("list-style-type: lower-roman", true), ("display: list-item", true), ("list-style-position: inside", false), ("list-style: inside", false), ("list-style-image: url(a.png)", false), ("list-style: url(a.png)", false), ("list-style-type: nonsense", false)])
    func onlyWhatWorksIsClaimed(declaration: String, isSupported: Bool) {
        #expect(CSSParser("@supports (\(declaration)) { p { color: red } }").parse().rules.isEmpty != isSupported)
    }
}
