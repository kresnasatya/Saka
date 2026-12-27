import Foundation

// MARK: - IntersectionMargins

struct IntersectionMargins {
    let root: ObserverMargin
    let scroll: ObserverMargin
}

// MARK: - ObserverMargin

// Four lengths from the top on, then 1 for each that is a percentage.
struct ObserverMargin {
    private let values: [Double]

    init(_ values: [Double]) {
        self.values = values.count == 8 ? values : Array(repeating: 0, count: 8)
    }

    func grow(_ rect: Rect) -> Rect {
        return Rect(
            left: rect.left - length(3, of: rect.width), top: rect.top - length(0, of: rect.height),
            right: rect.right + length(1, of: rect.width), bottom: rect.bottom + length(2, of: rect.height)
        )
    }

    private func length(_ side: Int, of size: CGFloat) -> CGFloat {
        return values[side + 4] == 1 ? size * CGFloat(values[side]) / 100 : CGFloat(values[side])
    }
}
