// MARK: - OpenTable

struct OpenTable {
    enum Step {
        case outOfFlow([LayoutID])
        case measuring([LayoutID])
        case settling([LayoutID])
    }

    let id: LayoutID
    let root: LayoutID
    var step: Step
    private var next: Int = 0

    init(id: LayoutID, root: LayoutID, outOfFlow: [LayoutID]) {
        self.id = id
        self.root = root
        self.step = .outOfFlow(outOfFlow)
    }

    mutating func pop(from boxes: [LayoutID]) -> LayoutID? {
        guard next < boxes.count else { return nil }
        defer { next += 1 }
        return boxes[next]
    }

    mutating func start(_ step: Step) {
        self.step = step
        next = 0
    }
}
