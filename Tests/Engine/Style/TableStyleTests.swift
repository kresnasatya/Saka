import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TableStyleTests {
    private static func evaluate(_ html: String, _ css: String = "", _ script: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<!DOCTYPE html><html><body>\(html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser(css).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        return withExtendedLifetime(page, { js.evaluate("function get(id, name) { return getComputedStyle(document.getElementById(id)).getPropertyValue(name); } String(\(script))") })
    }

    // HTML §15.3.3 and §15.3.8
    @Test(arguments: [
        ("<table id=x>", "border-spacing", "2px 2px"), ("<table id=x cellspacing=0>", "border-spacing", "0px 0px"), ("<table id=x width=300>", "width", "300px"), ("<table id=x width='50%'>", "box-sizing", "border-box"),
        ("<table id=x border>", "border-top-width", "1px"), ("<table id=x border=3>", "border-left-style", "outset"), ("<table id=x align=right>", "float", "right"), ("<table id=x bgcolor=ff6600>", "background-color", "rgb(255, 102, 0)"),
        ("<table id=x bgcolor=#abc>", "background-color", "rgb(170, 187, 204)"), ("<table id=x bgcolor=orange>", "background-color", "rgb(255, 165, 0)"), ("<table id=x bgcolor=chucknorris>", "background-color", "rgb(192, 0, 0)"),
        ("<table><tr><td id=x>", "padding-top", "1px"), ("<table cellpadding=7><tr><td id=x>", "padding-left", "7px"), ("<table border=2><tr><td id=x>", "border-top-width", "1px"), ("<table border=0><tr><td id=x>", "border-top-style", "none"),
        ("<table><tr><td id=x valign=BOTTOM>", "vertical-align", "bottom"), ("<table><tr><td id=x nowrap>", "white-space", "nowrap"), ("<table><tr><th id=x>", "font-weight", "700"),
        ("<table><tr id=x>", "display", "table-row"), ("<table><thead id=x>", "display", "table-header-group"), ("<table><tr><td id=x>", "display", "table-cell"), ("<table id=x>", "display", "table"), ("<table><col id=x>", "display", "table-column"),
        ("<table cellpadding=7><tr><td><table><tr><td id=x>", "padding-left", "1px"),
    ])
    func attributesAreStyles(html: String, property: String, expected: String) {
        #expect(Self.evaluate(html, "", "get('x', '\(property)')") == expected)
    }

    @Test(arguments: [
        ("border-spacing: 3px", "border-spacing", "3px 3px"), ("border-spacing: 3px 1em", "border-spacing", "3px 16px"), ("border-spacing: 3px; border-spacing: -1px", "border-spacing", "3px 3px"), ("border-collapse: collapse", "border-collapse", "collapse"),
        ("border-collapse: collapse; border-collapse: none", "border-collapse", "collapse"), ("table-layout: fixed", "table-layout", "fixed"), ("vertical-align: top", "vertical-align", "top"), ("vertical-align: top; vertical-align: 5", "vertical-align", "top"),
        ("display: table-cell; float: left", "display", "block"), ("display: table; float: left", "display", "table"),
    ])
    func declarationsAreRead(css: String, property: String, expected: String) {
        #expect(Self.evaluate("<div id=x>", "#x { \(css) }", "get('x', '\(property)')") == expected)
    }

    @Test(arguments: [
        ("display: table", true), ("display: table-cell", true), ("display: inline-table", false), ("border-collapse: collapse", true), ("border-spacing: 1px 2px", true), ("table-layout: fixed", true), ("vertical-align: middle", false),
    ])
    func supportsTellsWhatWorks(condition: String, expected: Bool) {
        #expect(SupportsCondition.evaluate("(\(condition))") == expected)
    }
}
