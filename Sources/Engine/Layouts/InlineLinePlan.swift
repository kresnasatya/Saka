import Foundation

struct InlineLinePlan: Equatable {
    let lines: [[Int]]
    var fits: Range<CGFloat>?
}
