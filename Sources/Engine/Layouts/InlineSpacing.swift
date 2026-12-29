import Foundation

// MARK: - InlineSpacing

struct InlineSpacing {
    var space: InlineSpace
    // CSS Text 3 §5.1: whether a line may break before the piece.
    var breaksBefore: Bool
    // CSS Text 3 §4.1.1 and HTML §4.5.28: a dropped space and a wbr take no room, but the line may break there.
    var breaksAfter: Bool

    init(space: InlineSpace, breaksBefore: Bool) {
        self.space = space
        self.breaksBefore = breaksBefore
        self.breaksAfter = false
    }

    static let none: InlineSpacing = InlineSpacing(space: .none, breaksBefore: true)

    // CSS Text 3 §4.1.1: of several spaces in a row, the first one stays.
    mutating func add(_ added: InlineSpace, wraps: Bool) {
        if case .none = space {
            space = added
        } else if wraps {
            breaksAfter = true
        }
    }
}

// MARK: - InlineSpace

// CSS Text 3 §4.1.1: a space has the font of its own text, also when it follows a piece of another one.
enum InlineSpace {
    case none
    case own
    case of(NodeID)
}
