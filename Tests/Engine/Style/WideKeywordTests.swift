import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct WideKeywordTests {
    private static let rules: String = """
        html, body, div, p { display: block; }
        #p { width: 50%; padding: 3px 4px; margin-top: 7px; border: 2px solid red; color: green; font: italic bold 20px serif; background-color: blue;
            opacity: 0.5; z-index: 4; position: relative; top: 5px; box-sizing: border-box; border-radius: 6px; overflow: hidden; white-space: pre; }
        """

    // CSS Cascading 4 §7.3
    @Test(arguments: [
        ("display: inherit", "display", "block"), ("display: INHERIT", "display", "block"), ("display: initial", "display", "inline"), ("display: unset", "display", "inline"),
        ("position: inherit", "position", "relative"), ("width: inherit", "width", "50%"), ("top: inherit", "top", "5px"), ("box-sizing: inherit", "box-sizing", "border-box"),
        ("padding: inherit", "padding-left", "4px"), ("margin: inherit", "margin-top", "7px"), ("margin-top: 9px; margin-top: unset", "margin-top", "0px"),
        ("border: inherit", "border-left-width", "2px"), ("border-top: inherit", "border-top-color", "rgb(255, 0, 0)"), ("border-color: inherit; border-style: solid", "border-left-color", "rgb(255, 0, 0)"),
        ("border-top-left-radius: inherit", "border-top-left-radius", "6px"), ("background: inherit", "background-color", "rgb(0, 0, 255)"), ("background-color: initial", "background-color", "rgba(0, 0, 0, 0)"),
        ("color: inherit", "color", "rgb(0, 128, 0)"), ("color: unset", "color", "rgb(0, 128, 0)"), ("color: initial", "color", "rgb(0, 0, 0)"), ("color: revert", "color", "rgb(0, 128, 0)"),
        ("font: inherit", "font-family", "serif"), ("font: inherit", "font-size", "20px"), ("font-size: initial", "font-size", "16px"), ("font-weight: initial", "font-weight", "400"), ("font-style: inherit", "font-style", "italic"),
        ("white-space: initial", "white-space", "normal"), ("opacity: inherit", "opacity", "0.5"), ("z-index: inherit", "z-index", "4"), ("overflow: inherit", "overflow-x", "hidden"),
        ("--x: 1; width: var(--none, inherit)", "width", "50%"),
    ])
    func aKeywordStandsForAnotherValue(declaration: String, name: String, expected: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><div id=p><span id=x style=\"\(declaration)\">word</span></div></body></html>", rules: Self.rules)
        #expect(try value(name, in: page) == expected)
    }

    // CSS Cascading 4 §7.2: the root element inherits the initial value.
    @Test func theRootInheritsTheInitialValue() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<html id=x><body>word</body></html>", rules: "html { display: inherit; color: inherit; width: inherit; }")
        #expect(try value("display", in: page) == "inline")
        #expect(try value("width", in: page) == "auto")
        #expect(try value("color", in: page) == "rgb(0, 0, 0)")
    }

    @Test func aChangeOfTheParentReachesTheChild() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><div id=p><div class=i><div id=x class=i>word</div></div></div></body></html>", rules: "html, body, div { display: block; } #p { padding-left: 3px; } #p.wide { padding-left: 30px; } .i { padding-left: inherit; }")
        #expect(try value("padding-left", in: page) == "3px")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: "document.getElementById('p').className = 'wide'")
        page.frame.render()
        #expect(try value("padding-left", in: page) == "30px")
        page.frame.js.run(script: "test", code: "document.getElementById('p').style.paddingLeft = '5px'")
        page.frame.render()
        #expect(try value("padding-left", in: page) == "5px")
        expectIncrementalMatchesFull(page)
    }

    private func value(_ name: String, in page: LayoutTestPage) throws -> String? {
        return StyleText.value(name, in: try #require(page.firstElement(id: "x")).style.computed)
    }
}
