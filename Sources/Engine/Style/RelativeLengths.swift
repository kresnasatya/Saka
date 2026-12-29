import Foundation

// MARK: - RelativeLengths

/// CSS Values 4 §6.1.1: em, ex, and ch measure the element's own font, and rem
/// measures the root element's font, so a length in those units becomes px
/// once the font-size is known. lh is the line height of the element.
/// CSS Values 4 §6.1.2: vw and vh are 1% of the viewport's width and height.
/// Saka uses the frame's viewport for every viewport size.
struct RelativeLengths {
    let font: TextStyle.Font
    let document: DocumentMetrics
    var lineHeight: LineHeight = .normal

    func px(_ raw: String?) -> CGFloat? {
        guard let raw else { return nil }
        // CSS Values 4 §6: a zero length may leave out its unit.
        if Double(raw) == 0 { return 0 }
        if raw.hasSuffix("rem") {
            guard let value = Double(raw.dropLast(3)) else { return nil }
            return CGFloat(value) * document.rootFontSize
        }
        guard let value = Double(raw.dropLast(2)) else { return nil }
        let amount: CGFloat = CGFloat(value)
        switch raw.suffix(2) {
        case "px": return amount
        case "em": return amount * font.size
        case "ex": return amount * scaledMetric({ $0.xHeight })
        case "ch": return amount * scaledMetric({ $0.measure("0") })
        case "lh": return amount * usedLineHeight
        case "vw": return amount * document.viewport.width / 100
        case "vh": return amount * document.viewport.height / 100
        default: return nil
        }
    }

    func length(_ raw: String?) -> Length? {
        guard let raw else { return nil }
        guard CalcExpression.isCalc(raw) else { return px(raw).map({ Length.px($0) }) ?? Length(css: raw) }
        guard var length: Length = CalcExpression.evaluate(raw, units: self) else { return nil }
        // CSS Values 4 §10.12: a result outside the allowed range is clamped to it.
        if length.percent == 0 { length.px = max(0, length.px) }
        return length
    }

    func signedLength(_ raw: String) -> Length? {
        let length: Length? = CalcExpression.isCalc(raw) ? CalcExpression.evaluate(raw, units: self) : length(raw)
        guard let length, length.px.isFinite, length.percent.isFinite else { return nil }
        return length
    }

    func positiveLength(_ raw: String) -> Length? {
        guard let length: Length = length(raw), length.px.isFinite, length.percent.isFinite,
            CalcExpression.isCalc(raw) || length.px >= 0 && length.percent >= 0
        else { return nil }
        return length
    }

    static func isFontRelative(_ raw: String) -> Bool {
        return uses(["em", "ex", "ch", "lh"], in: raw)
    }

    static func isViewportRelative(_ raw: String) -> Bool {
        return uses(["vw", "vh"], in: raw)
    }

    static func isRootRelative(_ raw: String) -> Bool {
        return uses(["rem"], in: raw)
    }

    private static func uses(_ units: [String], in raw: String) -> Bool {
        if units.contains(where: { raw.hasSuffix($0) }) { return true }
        guard CalcExpression.isCalc(raw) else {
            guard raw.contains(where: { $0 == " " || $0 == "(" }) else { return false }
            return raw.split(whereSeparator: { " (),*/".contains($0) }).contains(where: { (part: Substring) -> Bool in
                let unsigned: Substring = part.first == "-" || part.first == "+" ? part.dropFirst() : part
                guard let first: Character = unsigned.first, first.isNumber || first == "." else { return false }
                return units.contains(where: { part.hasSuffix($0) })
            })
        }
        let expression: String = raw.lowercased()
        return units.contains(where: { expression.contains($0) })
    }

    private var usedLineHeight: CGFloat {
        switch lineHeight {
        case .normal: return scaledMetric({ $0.linespace })
        case .number(let factor): return factor * font.size
        case .length(let length): return length
        }
    }

    private func scaledMetric(_ metric: (BrowserFont) -> CGFloat) -> CGFloat {
        let wholeSize: Int = max(1, Int(font.size.rounded()))
        let browserFont: BrowserFont = getFont(
            size: wholeSize,
            weight: font.weight.cssValue,
            style: font.style.browserFontStyle,
            family: font.family
        )
        return metric(browserFont) * font.size / CGFloat(wholeSize)
    }
}
