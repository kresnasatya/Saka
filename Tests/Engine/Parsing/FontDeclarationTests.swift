import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FontDeclarationTests {
    private static func font(_ css: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<!DOCTYPE html><html><body><div id=o><p id=x>word</p></div></body></html>",
            rules: "#o { font-family: serif; font-size: 20px; font-style: italic; } #x { \(css) }"
        )
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        return withExtendedLifetime(
            page,
            { js.evaluate("var s = getComputedStyle(document.getElementById('x')); [s.fontStyle, s.fontWeight, s.fontSize, s.fontFamily].join(' | ')") }
        )
    }

    // CSS Fonts 4 §2.7
    @Test(arguments: [
        ("font: 12px Arial", "normal | 400 | 12px | Arial"), ("font: 12px/1.5 Arial", "normal | 400 | 12px | Arial"), ("font: 12px / 30px Arial", "normal | 400 | 12px | Arial"),
        ("font: 12px/normal Arial", "normal | 400 | 12px | Arial"), ("font: bold 12px/150% Arial, serif", "normal | 700 | 12px | Arial, serif"),
        ("font: italic 12px/calc(1 + 1) 'Helvetica Neue', Arial", "italic | 400 | 12px | 'Helvetica Neue', Arial"), ("font: 14px \"A B\"", "normal | 400 | 14px | \"A B\""),
        ("font: italic small-caps 600 condensed 12px/2 Arial", "italic | 600 | 12px | Arial"), ("font: 600 italic 12px Arial", "italic | 600 | 12px | Arial"), ("font: normal 12px Arial", "normal | 400 | 12px | Arial"),
        ("font: BOLD 12PX Arial", "normal | 700 | 12px | Arial"), ("font: 2em/2 Arial", "normal | 400 | 40px | Arial"), ("font: 50%/1 Arial", "normal | 400 | 10px | Arial"), ("font: calc(1em + 4px) Arial", "normal | 400 | 24px | Arial"),
        ("--s: 12px/3; font: var(--s) Arial", "normal | 400 | 12px | Arial"), ("font: 12px/1.5 var(--none, Arial)", "normal | 400 | 12px | Arial"),
        ("font-weight: 700; font: 12px Arial", "normal | 400 | 12px | Arial"), ("font: 12px Arial; font-weight: 700", "normal | 700 | 12px | Arial"),
    ])
    func everyPartIsRead(css: String, expected: String) {
        #expect(Self.font(css) == expected)
    }

    // CSS 2.1 §4.2: a declaration with an illegal value is ignored.
    @Test(arguments: ["font: 12px", "font: Arial", "font: 12 Arial", "font: -12px Arial", "font: 12px/-1 Arial", "font: 12px/ Arial", "font: 12px Arial,", "font: 12px, Arial", "font: bold", "font: blue 12px Arial", "font: inherit"])
    func anInvalidFontChangesNothing(css: String) {
        #expect(Self.font(css) == "italic | 400 | 20px | serif")
    }

    @Test func theNextDeclarationIsStillRead() {
        #expect(Self.font("font: 12px/1.5 Arial; font-weight: 700") == "normal | 700 | 12px | Arial")
        #expect(Self.font("font: 12px/ ; font-weight: 700") == "italic | 700 | 20px | serif")
    }
}
