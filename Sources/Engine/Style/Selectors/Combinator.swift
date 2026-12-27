// MARK: - Combinator
// Selectors 4 §14
enum Combinator {
    case descendant
    case child
    case nextSibling
    case laterSibling

    init?(_ character: Character) {
        switch character {
        case ">": self = .child
        case "+": self = .nextSibling
        case "~": self = .laterSibling
        default: return nil
        }
    }

    var isSibling: Bool { self == .nextSibling || self == .laterSibling }
}
