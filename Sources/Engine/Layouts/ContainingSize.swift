import Foundation

// MARK: - ContainingSize

// CSS 2.1 §10.5: a percentage of a height that is not known counts as auto.
struct ContainingSize {
    let width: CGFloat
    let height: CGFloat?
    var rule: WidthRule = .written
    var itemHeight: ItemCell.Height = .own

    enum WidthRule {
        case written
        case natural
        case fixed(CGFloat)
    }
}
