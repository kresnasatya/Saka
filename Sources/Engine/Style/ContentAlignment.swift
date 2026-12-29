import Foundation

// MARK: - ContentAlignment

// CSS Box Alignment 3 §4.1 and §4.3
enum ContentAlignment: String {
    case normal
    case stretch
    case start
    case center
    case end
    case flexStart = "flex-start"
    case flexEnd = "flex-end"
    case left
    case right
    case spaceBetween = "space-between"
    case spaceAround = "space-around"
    case spaceEvenly = "space-evenly"

    var fills: Bool {
        return self == .normal || self == .stretch
    }

    var isHorizontal: Bool {
        return self == .left || self == .right
    }

    // CSS Box Alignment 3 §4.3: a value that spreads the items falls back to the start when there is
    // no free space, or nothing to spread.
    func spacing(of free: CGFloat, between count: Int, isRightToLeft: Bool) -> ContentSpacing {
        let shared: CGFloat = max(0, free)
        switch self {
        case .normal, .stretch, .start, .flexStart: return ContentSpacing(start: 0, between: 0)
        case .center: return ContentSpacing(start: free / 2, between: 0)
        case .end, .flexEnd: return ContentSpacing(start: free, between: 0)
        case .left: return ContentSpacing(start: isRightToLeft ? free : 0, between: 0)
        case .right: return ContentSpacing(start: isRightToLeft ? 0 : free, between: 0)
        case .spaceBetween: return ContentSpacing(start: 0, between: count > 1 ? shared / CGFloat(count - 1) : 0)
        case .spaceAround:
            let share: CGFloat = shared / CGFloat(max(1, count))
            return ContentSpacing(start: share / 2, between: share)
        case .spaceEvenly:
            let share: CGFloat = shared / CGFloat(count + 1)
            return ContentSpacing(start: share, between: share)
        }
    }
}

// MARK: - ContentSpacing

struct ContentSpacing: Equatable {
    let start: CGFloat
    let between: CGFloat
}
