import Foundation

// MARK: - GridSpace

// CSS Grid 1 §11.2: the available grid space is a length, or the constraint the grid is measured under.
enum GridSpace: Equatable {
    case definite(CGFloat)
    case minContent
    case maxContent

    var length: CGFloat? {
        guard case .definite(let length) = self else { return nil }
        return length
    }
}
