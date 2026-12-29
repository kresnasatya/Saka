import Foundation

// MARK: - ScrollAlignment

// CSSOM View §6.1: where the element ends up inside of what scrolls.
enum ScrollAlignment: String {
    case start
    case center
    case end
    case nearest

    func distance(from element: ClosedRange<CGFloat>, to box: ClosedRange<CGFloat>) -> CGFloat {
        let start: CGFloat = element.lowerBound - box.lowerBound
        let end: CGFloat = element.upperBound - box.upperBound
        switch self {
        case .start: return start
        case .center: return (start + end) / 2
        case .end: return end
        case .nearest:
            if (start >= 0 && end <= 0) || (start <= 0 && end >= 0) { return 0 }
            return abs(start) < abs(end) ? start : end
        }
    }
}
