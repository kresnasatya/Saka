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

    mutating func popNext() -> LayoutID? {
        let boxes: [LayoutID]
        switch step {
        case .outOfFlow(let found), .items(let found), .settling(let found, _): boxes = found
        }
        guard next < boxes.count else { return nil }
        defer { next += 1 }
        return boxes[next]
    }

    mutating func start(_ step: Step) {
        self.step = step
        next = 0
    }
}
