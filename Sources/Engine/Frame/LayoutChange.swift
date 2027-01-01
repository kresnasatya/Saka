// MARK: - LayoutChange

enum LayoutChange: Int, Comparable, Sendable {
    case none
    case animation
    case content

    static func < (lhs: LayoutChange, rhs: LayoutChange) -> Bool {
        return lhs.rawValue < rhs.rawValue
    }
}
