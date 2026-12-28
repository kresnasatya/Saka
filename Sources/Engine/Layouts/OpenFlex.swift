import Foundation

// MARK: - OpenFlex

struct OpenFlex {
    enum Step {
        case outOfFlow([LayoutID])
        case items([LayoutID])
    }

    let id: LayoutID
    private(set) var step: Step
    private var next: Int = 0

    init(id: LayoutID, outOfFlow: [LayoutID]) {
        self.id = id
        self.step = .outOfFlow(outOfFlow)
    }

    mutating func popNext() -> LayoutID? {
        let boxes: [LayoutID]
        switch step {
        case .outOfFlow(let found), .items(let found): boxes = found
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
