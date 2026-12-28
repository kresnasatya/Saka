import Foundation

struct InlineLinePlan: Equatable {
    let lines: [[Int]]
    static let rounding: CGFloat = 0.01

    var fits: Range<CGFloat>?
}
