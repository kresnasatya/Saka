import CoreText
import Foundation
import Testing

@testable import Engine
@testable import Platform

@Suite(.serialized)
struct FontFallbackTests {
    private func familyName(_ family: String) -> String {
        return CTFontCopyFamilyName(getFont(size: 13, weight: "normal", style: "roman", family: family).ctFont) as String
    }

    // CSS Fonts 4 §2.1: the list is in order of preference, and a family that is not there is skipped.
    @Test(arguments: [
        ("No Such Font, Courier New, serif", "Courier New"), (#""No Such Font", "helvetica neue", serif"#, "Helvetica Neue"), ("Georgia, sans-serif", "Georgia"),
        ("No Such Font, monospace", "Courier New"), ("No Such Font, SANS-SERIF", "Helvetica"), ("No Such Font", "Georgia"), (#""monospace""#, "Georgia"), ("", "Georgia"),
    ])
    func theFirstAvailableFamilyIsUsed(list: String, expected: String) {
        #expect(familyName(list) == expected)
    }

    @Test func familiesThatFallBackToTheSameFontAreEqual() {
        let serif: BrowserFont = getFont(size: 16, weight: "normal", style: "roman", family: "serif")
        let unknown: BrowserFont = getFont(size: 16, weight: "normal", style: "roman", family: "no-such-family")
        #expect(serif == unknown)
    }

    @Test func aSystemFontListUsesTheInterfaceFont() {
        #expect(familyName(#"-apple-system, system-ui, blinkmacsystemfont, "Segoe UI", roboto, sans-serif"#) == familyName("system-ui"))
    }
}
