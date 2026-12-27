// MARK: - OpenAbsolutes

struct OpenAbsolutes {
    let container: LayoutID
    let depth: OpenDepth
    let boxes: [LayoutID]
    private var stepIndex: Int = 0

    init(container: LayoutID, depth: OpenDepth, boxes: [LayoutID]) {
        self.container = container
        self.depth = depth
        self.boxes = boxes
    }

    mutating func popNext() -> AbsoluteStep? {
        guard stepIndex < boxes.count * 2 else { return nil }
        defer { stepIndex += 1 }
        let box: LayoutID = boxes[stepIndex / 2]
        return stepIndex.isMultiple(of: 2) ? .place(box) : .settle(box)
    }
}

// MARK: - AbsoluteStep

enum AbsoluteStep {
    case place(LayoutID)
    case settle(LayoutID)
}
