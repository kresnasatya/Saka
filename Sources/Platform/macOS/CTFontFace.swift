import Engine
import CoreText
import Foundation

// MARK: - CTFontFace

final class CTFontFace: FontFace, @unchecked Sendable {
    let ctFont: CTFont
    let metrics: FontMetrics

    init(_ ctFont: CTFont) {
        self.ctFont = ctFont
        self.metrics = FontMetrics(
            ascent: CTFontGetAscent(ctFont),
            descent: CTFontGetDescent(ctFont),
            leading: CTFontGetLeading(ctFont)
        )
    }

    var size: CGFloat { CTFontGetSize(ctFont) }
    var xHeight: CGFloat { CTFontGetXHeight(ctFont) }

    func advance(of text: String) -> CGFloat {
        return CGFloat(CTLineGetTypographicBounds(line(text), nil, nil, nil))
    }

    func caretOffsets(_ text: String) -> [CGFloat] {
        let line: CTLine = line(text)
        var offsets: [CGFloat] = [0]
        var index: Int = 0
        for character in text {
            index += character.utf16.count
            offsets.append(CTLineGetOffsetForStringIndex(line, index, nil))
        }
        return offsets
    }

    func inkBounds(of text: String) -> Rect {
        let bounds: CGRect = CTLineGetBoundsWithOptions(line(text), .useGlyphPathBounds)
        guard !bounds.isNull, !bounds.isEmpty else { return Rect(left: 0, top: 0, right: 0, bottom: 0) }
        return Rect(left: bounds.minX, top: -bounds.maxY, right: bounds.maxX, bottom: -bounds.minY)
    }

    func isEqual(to other: any FontFace) -> Bool {
        guard let other: CTFontFace = other as? CTFontFace else { return false }
        return CFEqual(ctFont, other.ctFont)
    }

    private func line(_ text: String) -> CTLine {
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont
        ]))
    }
}

extension BrowserFont {
    var ctFont: CTFont { (face as! CTFontFace).ctFont }
}
