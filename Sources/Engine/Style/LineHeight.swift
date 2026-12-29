import Foundation

// MARK: - LineHeight

// CSS Inline 3 §5.1: a number is inherited as a number, and a percentage as the length it gives.
enum LineHeight: Hashable {
    case normal
    case number(CGFloat)
    case length(CGFloat)

    init?(css raw: String, units: RelativeLengths) {
        let value: String = GridValueScanner.normalized(raw)
        if value == "normal" {
            self = .normal
        } else if let number: CGFloat = FlexDeclaration.factor(value) {
            self = .number(number)
        } else if let number: CGFloat = CalcExpression.number(value, units: units) {
            // CSS Values 4 §10.12: a result outside the allowed range is clamped to it.
            self = .number(max(0, number))
        } else if let length: Length = units.positiveLength(value) {
            self = .length(max(0, length.px + units.font.size * length.percent / 100))
        } else {
            return nil
        }
    }
}
