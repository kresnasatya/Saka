import Foundation

// MARK: - CanvasTextMetrics

// HTML §4.12.5.1.12 "TextMetrics", for text that starts at its point on the alphabetic baseline.
struct CanvasTextMetrics {
    private let width: CGFloat
    private let ink: Rect
    private let font: BrowserFont

    init(_ text: String, font: BrowserFont) {
        self.width = text.isEmpty ? 0 : font.measure(text)
        self.ink = text.isEmpty ? Rect(left: 0, top: 0, right: 0, bottom: 0) : font.face.inkBounds(of: text)
        self.font = font
    }

    var numbers: [Double] {
        let ascent: CGFloat = font.ascent
        let descent: CGFloat = font.descent
        let share: CGFloat = font.face.size / max(ascent + descent, 0.001)
        return [
            width, 0 - ink.left, ink.right, ascent, descent, 0 - ink.top, ink.bottom, ascent * share, descent * share, ascent * 0.8, 0, 0 - descent,
        ].map({ Double($0) })
    }
}
