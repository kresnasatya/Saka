import Foundation

// MARK: - OpenFlex

struct OpenFlex {
    enum Step {
        case outOfFlow([LayoutID])
        case items([LayoutID])
        case settling([LayoutID], contentHeight: CGFloat)
    }

    let id: LayoutID
    private(set) var step: Step
    private var next: Int = 0

    init(id: LayoutID, outOfFlow: [LayoutID]) {
        self.id = id
        self.step = .outOfFlow(outOfFlow)
    }

    var contentHeight: CGFloat? {
        guard case .settling(_, let height) = step else { return nil }
        return height
    }

    private var boxes: [LayoutID] {
        switch step {
        case .outOfFlow(let boxes), .items(let boxes), .settling(let boxes, _): return boxes
        }
    }

    var last: LayoutID? {
        return next > 0 ? boxes[next - 1] : nil
    }

    mutating func popNext() -> LayoutID? {
        let boxes: [LayoutID] = boxes
        guard next < boxes.count else { return nil }
        defer { next += 1 }
        return boxes[next]
    }

    mutating func start(_ step: Step) {
        self.step = step
        next = 0
    }
}
