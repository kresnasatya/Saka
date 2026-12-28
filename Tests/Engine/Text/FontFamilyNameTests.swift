import Testing

@testable import Engine

@Suite
struct FontFamilyNameTests {
    @Test(arguments: [
        ("serif", ["serif"]), ("-apple-system,system-ui , Sans-Serif", ["-apple-system", "system-ui", "Sans-Serif"]), ("Times  New\n Roman, serif", ["Times New Roman", "serif"]),
        ("", []), (" , ,a", ["a"]),
    ])
    func namesAreSplitAtCommas(css: String, expected: [String]) {
        #expect(FontFamilyName.list(css) == expected.map({ FontFamilyName(text: $0, isQuoted: false) }))
    }

    // CSS Fonts 4 §2.1.1: a quoted name is a family, never a generic keyword.
    @Test func quotedNamesKeepTheirCommasAndSpaces() {
        #expect(FontFamilyName.list(#""a,  b" , 'serif'"#) == [FontFamilyName(text: "a,  b", isQuoted: true), FontFamilyName(text: "serif", isQuoted: true)])
    }

    @Test func anOpenQuoteEndsWithTheText() {
        #expect(FontFamilyName.list(#"a, "b, c"#) == [FontFamilyName(text: "a", isQuoted: false), FontFamilyName(text: "b, c", isQuoted: true)])
    }
}
