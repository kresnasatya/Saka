import Foundation

// MARK: - InlineTextRun

struct InlineTextRun {
    let node: LayoutDOMView
    let lineFont: LineFont
    let whiteSpace: WhiteSpaceMode
    let isAbbr: Bool

    var font: BrowserFont { lineFont.font }

    func withFont(_ lineFont: LineFont) -> InlineTextRun {
        return InlineTextRun(
            node: node,
            lineFont: lineFont,
            whiteSpace: whiteSpace,
            isAbbr: isAbbr
        )
    }
}
