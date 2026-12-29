import Foundation

// MARK: - EmptyFontFace

// CSS Fonts 4 §2.5: text with a font size of 0 is not shown and takes no room.
final class EmptyFontFace: FontFace {
    let size: CGFloat = 0
    let metrics: FontMetrics = FontMetrics(ascent: 0, descent: 0, leading: 0)
    let xHeight: CGFloat = 0

    func advance(of text: String) -> CGFloat {
        return 0
    }

    func caretOffsets(_ text: String) -> [CGFloat] {
        return Array(repeating: 0, count: text.count + 1)
    }

    func inkBounds(of text: String) -> Rect {
        return Rect(left: 0, top: 0, right: 0, bottom: 0)
    }

    func outline(of text: String) -> BrowserPath {
        return BrowserPath()
    }

    func isEqual(to other: any FontFace) -> Bool {
        return other is EmptyFontFace
    }
}
