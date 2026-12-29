import Foundation

// MARK: - InlineExtent

struct InlineExtent: Equatable {
    var ascent: CGFloat
    var descent: CGFloat

    static let zero: InlineExtent = InlineExtent(ascent: 0, descent: 0)
    static let none: InlineExtent = InlineExtent(ascent: -.infinity, descent: -.infinity)

    init(ascent: CGFloat, descent: CGFloat) {
        self.ascent = ascent
        self.descent = descent
    }

    init(_ font: BrowserFont) {
        self.init(ascent: font.ascent, descent: font.descent)
    }

    var isNone: Bool { ascent == -.infinity }

    var height: CGFloat { isNone ? 0 : ascent + descent }

    var orZero: InlineExtent { isNone ? .zero : self }

    func union(_ other: InlineExtent) -> InlineExtent {
        return InlineExtent(ascent: max(ascent, other.ascent), descent: max(descent, other.descent))
    }
}
