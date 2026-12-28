import Testing

@testable import Engine

@Suite
struct FontFamilyParsingTests {
    @Test(arguments: [
        ("system-ui", "system-ui"), ("-apple-system,system-ui, sans-serif", "-apple-system,system-ui, sans-serif"), ("Times New Roman, serif", "Times New Roman, serif"),
        (#""Segoe UI", 'a;b}c', serif"#, #""Segoe UI", 'a;b}c', serif"#), ("var(--font, a), serif", "var(--font, a), serif"),
    ])
    func theWholeListIsKept(value: String, expected: String) {
        #expect(CSSParser("font-family: \(value); color: red").body() == ["font-family": expected, "color": "red"])
    }

    @Test func importantIsNotPartOfTheList() {
        let parts: (normal: [String: String], important: [String: String]) = CSSParser("font-family: a, b !important; color: red").bodyParts()
        #expect(parts.important == ["font-family": "a, b"])
        #expect(parts.normal == ["color": "red"])
    }

    @Test func anEmptyListIsDropped() {
        #expect(CSSParser("font-family: ; color: red").body() == ["color": "red"])
    }
}
