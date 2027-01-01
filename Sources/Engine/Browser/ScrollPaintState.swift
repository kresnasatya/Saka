import Foundation

// MARK: - ScrollPaintState

struct ScrollPaintState {
    var needsPaint: Bool = false
    var pendingTarget: CGFloat? = nil
    var skipsFrame: Bool = false
}
