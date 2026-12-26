import Foundation

// MARK: - ItemAlignment

// CSS Box Alignment 3 §4.1
enum ItemAlignment: String {
    case normal
    case stretch
    case start
    case center
    case end
    case flexStart = "flex-start"
    case flexEnd = "flex-end"
    case selfStart = "self-start"
    case selfEnd = "self-end"
    case left
    case right

    var fills: Bool {
        return self == .normal || self == .stretch
    }

    var isHorizontal: Bool {
        return self == .left || self == .right
    }

    func offset(in free: CGFloat, isRightToLeft: Bool = false) -> CGFloat {
        switch self {
        case .normal, .stretch, .start, .flexStart, .selfStart: return 0
        case .center: return free / 2
        case .end, .flexEnd, .selfEnd: return free
        case .left: return isRightToLeft ? free : 0
        case .right: return isRightToLeft ? 0 : free
        }
    }
}
