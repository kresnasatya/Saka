import CoreText
import Foundation
import Testing

@testable import Engine
@testable import Platform

@Suite(.serialized)
struct CTFontFaceTests {
    @Test func caretOffsetsStepOncePerCharacterAndEndAtTheMeasuredWidth() {
        let font: BrowserFont = getFont(size: 16, weight: "normal", style: "roman")

        let offsets: [CGFloat] = font.caretOffsets("hello")

        #expect(offsets.count == 6)
        #expect(offsets.first == 0)
        #expect(zip(offsets, offsets.dropFirst()).allSatisfy({ $0 < $1 }))
        #expect(abs((offsets.last ?? 0) - font.measure("hello")) < 0.5)
    }

    @Test func caretOffsetsNeverSplitAnEmoji() {
        let font: BrowserFont = getFont(size: 16, weight: "normal", style: "roman")

        #expect(font.caretOffsets("a👍🏽b").count == 4)
        #expect(font.caretOffsets("").count == 1)
    }

    private func familyName(_ font: CTFont) -> String {
        return CTFontCopyFamilyName(font) as String
    }

    /// CSS Fonts 4 §2.1.5: `system-ui` is the platform's user interface font.
    @Test func systemUIFamilyIsThePlatformInterfaceFont() throws {
        let expected: CTFont = try #require(CTFontCreateUIFontForLanguage(.system, 13, nil))
        let font: BrowserFont = getFont(size: 13, weight: "normal", style: "roman", family: "system-ui")

        #expect(familyName(font.ctFont) == familyName(expected))
        #expect(font.size == 13)
    }

    @Test func boldSystemUIStaysInTheInterfaceFont() throws {
        let expected: CTFont = try #require(CTFontCreateUIFontForLanguage(.system, 13, nil))
        let font: BrowserFont = getFont(size: 13, weight: "bold", style: "roman", family: "system-ui")

        #expect(familyName(font.ctFont) == familyName(expected))
        #expect(CTFontGetSymbolicTraits(font.ctFont).contains(.traitBold))
    }

    @Test func xHeightIsTheOneCoreTextReports() {
        let font: BrowserFont = getFont(size: 100, weight: "normal", style: "roman", family: "serif")

        #expect(font.xHeight > 0)
        #expect(font.xHeight == CTFontGetXHeight(font.ctFont))
    }

    @Test func serifStaysGeorgia() {
        let font: BrowserFont = getFont(size: 13, weight: "normal", style: "roman", family: "serif")

        #expect(familyName(font.ctFont) == "Georgia")
    }
}
