import Foundation
import Testing

@testable import Engine

@Suite struct FontFaceTests {
    @Test func metricsComeFromTheFace() {
        let font: BrowserFont = BrowserFont(face: FixedWidthFace())

        #expect(font.ascent == 8)
        #expect(font.descent == 2)
        #expect(font.linespace == 11)
        #expect(font.xHeight == 5)
        #expect(font.size == 10)
        #expect(font.spaceWidth == 6)
        #expect(font.caretOffsets("ab") == [0, 6, 12])
    }

    @Test func repeatedTextIsMeasuredOnce() {
        let face: FixedWidthFace = FixedWidthFace()
        let font: BrowserFont = BrowserFont(face: face)
        let before: Int = face.advanceCalls

        #expect(font.measure("abc") == 18)
        #expect(font.measure("abc") == 18)
        #expect(face.advanceCalls == before + 1)
        #expect(font.measure("") == 0)
    }

    @Test func copiesOfAFontShareWhatWasMeasured() {
        let face: FixedWidthFace = FixedWidthFace()
        let font: BrowserFont = BrowserFont(face: face)
        let copy: BrowserFont = font
        let before: Int = face.advanceCalls

        #expect(font.measure("abc") == 18)
        #expect(copy.measure("abc") == 18)
        #expect(face.advanceCalls == before + 1)
        #expect(copy == font)
    }

    @Test func familiesThatFallBackToTheSameFontAreEqual() {
        let serif: BrowserFont = getFont(size: 16, weight: "normal", style: "roman", family: "serif")
        let unknown: BrowserFont = getFont(size: 16, weight: "normal", style: "roman", family: "no-such-family")
        #expect(serif == unknown)
    }

    @Test func differentFontsAreNotEqual() {
        let font: BrowserFont = getFont(size: 16, weight: "normal", style: "roman")
        #expect(font != getFont(size: 17, weight: "normal", style: "roman"))
        #expect(font != getFont(size: 16, weight: "bold", style: "roman"))
        #expect(font != getFont(size: 16, weight: "normal", style: "italic"))
        #expect(font != getFont(size: 16, weight: "normal", style: "roman", family: "monospace"))
        #expect(font != BrowserFont(face: FixedWidthFace()))
        #expect(BrowserFont(face: FixedWidthFace()) != font)
    }
}

// MARK: - FixedWidthFace

private final class FixedWidthFace: FontFace, @unchecked Sendable {
    let size: CGFloat = 10
    let metrics: FontMetrics = FontMetrics(ascent: 8, descent: 2, leading: 1)
    let xHeight: CGFloat = 5
    private(set) var advanceCalls: Int = 0

    func advance(of text: String) -> CGFloat {
        advanceCalls += 1
        return CGFloat(text.count) * 6
    }

    func caretOffsets(_ text: String) -> [CGFloat] {
        return (0...text.count).map({ CGFloat($0) * 6 })
    }

    func inkBounds(of text: String) -> Rect {
        return Rect(left: 0, top: -8, right: CGFloat(text.count) * 6, bottom: 2)
    }

    func outline(of text: String) -> BrowserPath {
        return BrowserPath()
    }

    func isEqual(to other: any FontFace) -> Bool {
        return other is FixedWidthFace
    }
}
