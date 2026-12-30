import Testing

@testable import Engine
@testable import TestSupport

// CSS Cascading 4 §3.2
@Suite(.serialized)
@MainActor
struct AllPropertyTests {
    private static let rules: String = """
        html, body, div { display: block; }
        #p { width: 50%; padding: 3px; color: green; font: italic bold 20px serif; border: 2px solid red; opacity: 0.5; transform: translate(4px, 5px); cursor: pointer; }
        #x { display: block; width: 70px; margin: 9px; color: blue; border-radius: 6px; overflow: hidden; cursor: text; pointer-events: none; direction: rtl; font-weight: bold; --mine: 1; }
        """

    // MARK: - Keywords

    @Test(arguments: [
        ("initial", "display", "inline"), ("initial", "width", "auto"), ("initial", "margin-top", "0px"), ("initial", "color", "rgb(0, 0, 0)"), ("initial", "font-size", "16px"), ("initial", "font-weight", "400"),
        ("initial", "border-top-left-radius", "0px"), ("initial", "overflow-x", "visible"), ("initial", "opacity", "1"),
        ("unset", "display", "inline"), ("unset", "width", "auto"), ("unset", "color", "rgb(0, 128, 0)"), ("UNSET", "font-style", "italic"), ("unset", "border-top-left-radius", "0px"),
        ("inherit", "display", "block"), ("inherit", "width", "50%"), ("inherit", "padding-left", "3px"), ("inherit", "color", "rgb(0, 128, 0)"), ("inherit", "border-left-width", "2px"),
        ("inherit", "border-top-left-radius", "0px"), ("inherit", "opacity", "0.5"), ("inherit", "transform", "matrix(1, 0, 0, 1, 4, 5)"), ("inherit", "margin-top", "0px"),
    ])
    func everyPropertyIsReset(keyword: String, name: String, expected: String) throws {
        #expect(try value(name, style: "all: \(keyword)") == expected)
    }

    @Test(arguments: ["initial", "inherit", "unset"])
    func directionAndCustomPropertiesStay(keyword: String) throws {
        #expect(try value("direction", style: "all: \(keyword)") == "rtl")
        #expect(evaluate("x.style.all = '\(keyword)'; getComputedStyle(x).getPropertyValue('--mine')") == "1")
    }

    @Test(arguments: [("initial", "auto,auto"), ("unset", "pointer,auto"), ("inherit", "pointer,auto")])
    func thePointerIsResetToo(keyword: String, expected: String) {
        #expect(evaluate("x.style.all = '\(keyword)'; [getComputedStyle(x).cursor, getComputedStyle(x).pointerEvents].join()") == expected)
    }

    // MARK: - The cascade

    @Test(arguments: [
        ("all: initial; color: red", "color", "rgb(255, 0, 0)"), ("color: red; all: initial", "color", "rgb(0, 0, 0)"), ("color: red !important; all: initial", "color", "rgb(255, 0, 0)"),
        ("color: red; all: initial !important", "color", "rgb(0, 0, 0)"), ("--k: initial; all: var(--k)", "width", "auto"), ("--k: nonsense; all: var(--k)", "width", "auto"),
        ("all: red", "width", "70px"), ("all: initial initial", "width", "70px"), ("all: revert", "width", "70px"), ("all: revert-layer", "width", "70px"), ("all:", "width", "70px"),
    ])
    func itIsAShorthand(style: String, name: String, expected: String) throws {
        #expect(try value(name, style: style) == expected)
    }

    @Test func aStrongerRuleStillWins() throws {
        #expect(try value("width", style: "", rules: "div { all: unset; } #x.none { all: unset; }") == "70px")
        #expect(try value("width", style: "", rules: "#x#x { all: unset; }") == "auto")
        #expect(try value("width", style: "", rules: "#x#x { all: unset; } #x#x { width: 5px; }") == "5px")
    }

    // MARK: - Scripts

    @Test(arguments: [
        ("x.style.all = 'initial'; [x.style.all, x.style.color, x.style.direction === '', x.style.getPropertyPriority('all') === ''].join()", "initial,initial,true,true"),
        ("x.style.all = 'initial'; x.style.color = 'red'; x.style.all", ""), ("x.style.all = 'initial'; x.style.direction = 'ltr'; x.style.all = ''; x.style.cssText", "direction: ltr;"),
        ("x.style.animation = x.style.transition = 'initial'; x.style.cssText", "animation: initial; transition: initial;"), ("x.style.all = 'red'; x.style.cssText", ""), ("x.style.setProperty('all', 'unset', 'important'); x.style.getPropertyPriority('all')", "important"), ("getComputedStyle(x).all", ""),
        ("['initial', 'INHERIT', 'unset', 'revert', 'red', ''].map(function (value) { return CSS.supports('all', value); }).join()", "true,true,true,false,false,false"),
        ("[CSS.supports('width', 'inherit'), CSS.supports('margin', 'unset'), CSS.supports('nonsense', 'initial')].join()", "true,true,false"),
    ])
    func scriptsCanUseIt(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    // MARK: - Changes

    @Test func aChangeOfTheParentReachesTheChild() {
        #expect(evaluate("x.style.all = 'inherit'; var before = getComputedStyle(x).paddingLeft; x.parentNode.style.paddingLeft = '30px'; [before, getComputedStyle(x).paddingLeft].join()") == "3px,30px")
        #expect(evaluate("x.style.all = 'initial'; var before = getComputedStyle(x).display; x.style.all = ''; [before, getComputedStyle(x).display].join()") == "inline,block")
    }

    private func page(style: String, rules: String) -> LayoutTestPage {
        return LayoutTestPage(html: "<html><body><div id=p><div id=x style=\"\(style)\">word</div></div></body></html>", rules: Self.rules + rules)
    }

    private func value(_ name: String, style: String, rules: String = "") throws -> String? {
        let page: LayoutTestPage = page(style: style, rules: rules)
        return StyleText.value(name, in: try #require(page.firstElement(id: "x")).style.computed)
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = page(style: "", rules: "")
        return withExtendedLifetime(page, { () -> String? in
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.run(script: "setUp", code: "var x = document.getElementById('x');")
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("(0, eval)(__code)")
        })
    }
}
