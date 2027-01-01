import Testing

@testable import Engine

// CSS 2.1 §4.2: a declaration with an illegal value is ignored.
struct InvalidValueTests {
    private nonisolated static let valid: [(String, String)] = [
        ("display", "block"), ("position", "relative"), ("float", "left"), ("clear", "both"), ("overflow", "hidden"), ("z-index", "3"), ("content-visibility", "hidden"),
        ("width", "9px"), ("height", "50%"), ("box-sizing", "border-box"), ("aspect-ratio", "16 / 9"), ("margin-top", "auto"), ("padding-top", "9px"), ("zoom", "2"),
        ("border-top-width", "thin"), ("border-top-style", "solid"), ("border-top-color", "navy"), ("border-radius", "9px"), ("outline-width", "2px"), ("outline-style", "dashed"), ("outline-color", "red"),
        ("color", "red"), ("visibility", "hidden"), ("font-size", "20px"), ("font-style", "italic"), ("font-weight", "bold"), ("white-space", "pre"), ("direction", "rtl"), ("text-align", "center"),
        ("background-color", "red"), ("background-image", "url(a.png)"), ("background-size", "cover"), ("image-rendering", "crisp-edges"), ("object-fit", "cover"),
        ("opacity", "0.5"), ("mix-blend-mode", "multiply"), ("transform", "translate(5px, 5px)"), ("filter", "blur(2px)"), ("cursor", "pointer"), ("pointer-events", "none"),
    ]

    // MARK: - One property

    @Test(arguments: valid)
    func theValueBeforeItStays(name: String, value: String) {
        #expect(Self.declared("\(name): \(value); \(name): nonsense") == [name: value])
        #expect(Self.declared("\(name): \(value); \(name): nonsense(1px)") == [name: value])
        #expect(Self.declared("\(name): nonsense; \(name): \(value)") == [name: value])
        #expect(Self.declared("\(name): \(value) !important; \(name): nonsense !important") == [name: value])
        #expect(Self.declared("\(name): nonsense; order: 2") == ["order": "2"])
    }

    @Test(arguments: [
        ("width", "-5px"), ("width", "5"), ("width", "5px 6px"), ("width", "100dvh"), ("height", "min(5px, 6px)"), ("padding-left", "-1px"), ("padding-left", "auto"), ("opacity", "infinity"), ("opacity", "1px"), ("z-index", "1.5"),
        ("font-weight", "0"), ("font-weight", "1001"), ("font-size", "-1px"), ("font-size", "5"), ("color", "red blue"), ("color", "#12"), ("color", "oklch(50% 0.1 20)"), ("color", "none"), ("display", "block\\9"), ("zoom", "-1"),
        ("border-top-width", "5%"), ("border-top-width", "-1px"), ("aspect-ratio", "a / b"), ("margin-left", "thin"), ("direction", "left"), ("transform", "translate"), ("background-image", "red"),
    ])
    func aValueThatOnlyLooksRightIsDropped(name: String, value: String) {
        #expect(Self.declared("\(name): \(value); order: 2") == ["order": "2"])
    }

    @Test(arguments: [
        ("color", "currentcolor"), ("color", "#1234"), ("color", "hsl(20 50% 50%)"), ("color", "transparent"), ("width", "calc(50% - 2px)"), ("width", "0"), ("width", "fit-content"), ("width", "12pt"), ("margin-left", "-5%"), ("margin-left", "calc(1px + 2px)"),
        ("display", "contents"), ("display", "table-cell"), ("display", "inline-grid"), ("position", "sticky"), ("cursor", "not-allowed"), ("transform", "none"), ("transform", "scale(2)"), ("filter", "none"), ("font-size", "small"), ("font-size", "120%"),
        ("font-weight", "650"), ("background-image", "linear-gradient(red, blue)"), ("text-align", "justify"), ("opacity", "1"), ("opacity", "50%"), ("float", "none"), ("color", "inherit"), ("width", "unset"), ("color", "var(--x)"), ("width", "calc(var(--x) * 2)"),
        ("font-family", "nonsense"), ("made-up", "nonsense"), ("--x", "nonsense"),
    ])
    func whatCSSKnowsIsKept(name: String, value: String) {
        #expect(Self.declared("\(name): \(value)") == [name: value])
    }

    // CSS Syntax 3 §4.2
    @Test(arguments: [("display", "BLOCK", "block"), ("color", "RED", "red"), ("width", "9PX", "9px"), ("background-image", "url(A.png)", "url(A.png)")])
    func lettersOfAnyCaseAreRead(name: String, value: String, expected: String) {
        #expect(Self.declared("\(name): \(value)") == [name: expected])
    }

    @Test func theNextDeclarationIsNotPartOfABrokenOne() {
        #expect(Self.declared("color: red width: 5px; height: 6px") == ["height": "6px"])
        #expect(Self.declared("color: red /* a */ ; height: 6px /* b */") == ["color": "red", "height": "6px"])
    }

    // MARK: - Shorthands

    @Test(arguments: [
        ("margin", "5px", "1px nonsense"), ("padding", "5px", "1px -2px"), ("border-width", "5px", "1px nonsense"), ("border-style", "solid", "dotted nonsense"), ("border-color", "red", "blue nonsense"),
        ("border", "5px solid red", "1px solid nonsense"), ("border", "5px solid red", "nonsense"), ("border-top", "5px solid red", "1px solid oklch(50% 0.1 20)"), ("outline", "5px solid red", "1px nonsense solid"),
    ])
    func aShorthandIsDroppedAsAWhole(name: String, first: String, second: String) {
        #expect(Self.declared("\(name): \(first); \(name): \(second)") == Self.declared("\(name): \(first)"))
        #expect(!Self.declared("\(name): \(first)").isEmpty)
    }

    @Test(arguments: [
        ("margin", "0 auto", 4), ("margin", "1px -5% 2pt calc(1px + 2px)", 4), ("border", "0", 4), ("border", "none", 4), ("border", "1px solid navy", 12), ("border", "medium none currentColor", 12), ("border", "1px solid rgba(0, 0, 0, 0.1)", 12),
        ("outline", "none", 1), ("outline", "0", 1), ("padding", "inherit", 4), ("transition", "opacity 1s", 1), ("animation", "spin 1s linear", 1),
    ])
    func aGoodShorthandIsKept(name: String, value: String, count: Int) {
        #expect(Self.declared("\(name): \(value)").count == count)
    }

    private static func declared(_ css: String) -> [String: String] {
        return CSSParser(css).body()
    }
}
