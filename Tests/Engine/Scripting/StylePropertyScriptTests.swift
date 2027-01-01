import Testing

@testable import Engine
@testable import TestSupport

// CSSOM §6.6.1
@Suite(.serialized)
@MainActor
struct StylePropertyScriptTests {
    // CSS Cascading 4 §3.2
    @Test(arguments: [
        ("x.style.all = 'initial'; [x.style.all, x.style.color, x.style.direction === '', x.style.getPropertyPriority('all') === ''].join()", "initial,initial,true,true"),
        ("x.style.all = 'initial'; x.style.color = 'red'; x.style.all", ""), ("x.style.all = 'initial'; x.style.direction = 'ltr'; x.style.all = ''; x.style.cssText", "direction: ltr;"),
        ("x.style.animation = x.style.transition = 'initial'; x.style.cssText", "animation: initial; transition: initial;"), ("x.style.all = 'red'; x.style.cssText", ""), ("x.style.setProperty('all', 'unset', 'important'); x.style.getPropertyPriority('all')", "important"), ("getComputedStyle(x).all", ""),
        ("['initial', 'INHERIT', 'unset', 'revert', 'red', ''].map(function (value) { return CSS.supports('all', value); }).join()", "true,true,true,false,false,false"),
        ("[CSS.supports('width', 'inherit'), CSS.supports('margin', 'unset'), CSS.supports('nonsense', 'initial')].join()", "true,true,false"),
        ("x.style.all = 'inherit'; var before = getComputedStyle(x).paddingLeft; x.parentNode.style.paddingLeft = '30px'; [before, getComputedStyle(x).paddingLeft].join()", "3px,30px"),
    ])
    func allIsAProperty(code: String, expected: String) {
        #expect(value(code) == expected)
    }

    // CSS Flexbox 1 §7.1
    @Test func flexSetsItsParts() {
        #expect(value("""
            var s = x.style; s.flex = '1 2 3px'; s.flexDirection = 'column'; s.flexDirection = 'nonsense'; s.justifyContent = 'center'; s.order = 4;
            var all = [s.flexGrow, s.flexShrink, s.flexBasis, s.flex, s.flexDirection, s.justifyContent, s.order, 'alignContent' in s, 'flexFlow' in s]; s.flex = ''; all.concat([s.flexGrow === '', s.flex === '']).join()
        """) == "1,2,3px,1 2 3px,column,center,4,true,true,true,true")
        #expect(value("[CSS.supports('display', 'flex'), CSS.supports('(flex: 1) and (order: 2)'), CSS.supports('display', 'inline-flex')].join()") == "true,true,true")
    }

    // CSS Grid 1 §7.2
    @Test func gridPropertiesAreWrittenAndRead() {
        #expect(value("""
            var s = x.style; s.gridTemplateColumns = '1fr 2fr'; s.gridTemplateColumns = 'nonsense'; s.gap = '1px 2px'; s.gridArea = '1 / 2'; s.gap = '-1px';
            var all = [s.gridTemplateColumns, s.gap, s.rowGap, s.gridColumnStart, s.gridColumn, s.gridArea]; s.gap = ''; all.concat([s.gap, s.rowGap]).join('|')
        """) == "1fr 2fr|1px 2px|1px|2|2|1 / 2||")
    }

    // CSS Position 3 §3.2
    @Test(arguments: [
        ("x.style.inset = '1px 2px'; [x.style.top, x.style.right, x.style.bottom, x.style.left, x.style.inset].join()", "1px,2px,1px,2px,1px 2px"),
        ("x.style.right = '10%'; x.style.right + getComputedStyle(x).right", "10%10%"),
        ("x.style.inset = '1px'; x.style.inset = 'nonsense'; x.style.bottom", "1px"),
    ])
    func insetSetsItsEdges(code: String, expected: String) {
        #expect(value(code) == expected)
    }

    // CSS Inline 3 §5.1
    @Test(arguments: [("'3'", "48px"), ("''", "normal"), ("'-3'", "32px")])
    func aLineHeightIsWritten(height: String, expected: String) {
        #expect(value("x.style.lineHeight = '2'; getComputedStyle(x).lineHeight; x.style.lineHeight = \(height); getComputedStyle(x).lineHeight") == expected)
    }

    // CSS Containment 2 §4
    @Test func contentVisibilityIsWritten() {
        #expect(value("x.style.contentVisibility = 'HIDDEN'; getComputedStyle(x).contentVisibility") == "hidden")
        #expect(value("CSS.supports('content-visibility', 'auto')") == "false")
    }

    // CSS UI 4 §6.2
    @Test func pointerEventsIsWritten() {
        #expect(value("x.style.pointerEvents") == "")
        #expect(value("x.style.pointerEvents = 'none'; x.style.pointerEvents + getComputedStyle(x).pointerEvents") == "nonenone")
    }

    // CSS Lists 3 §3.6
    @Test func aListStyleReachesTheItems() {
        let html: String = "<ul id=x><li id=a>x</ul>"
        #expect(value(html: html, """
            var s = x.style, a = document.getElementById('a'), get = function (name) { return getComputedStyle(a).getPropertyValue(name); };
            s.listStyle = 'none'; var out = [s.listStyleType, s.listStyle, get('list-style-type'), get('list-style')];
            s.listStyleType = 'square'; s.listStyleType = 'nonsense'; out.push(get('list-style-type'), get('display')); s.listStyle = ''; out.push(get('list-style-type')); out.join('|')
        """) == "none|outside none|none|outside none|square|list-item|disc")
    }

    // MARK: - Helpers

    private func value(html: String = "<div id=p style='padding: 3px'><div id=x>word</div></div>", _ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<!DOCTYPE html><html><body>\(html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet)
        page.frame.setNeedsRender()
        page.frame.render()
        return withExtendedLifetime(page, { () -> String? in
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.run(script: "setUp", code: "var x = document.getElementById('x');")
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
