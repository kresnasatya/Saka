// MARK: - OpenAbsolutes

struct OpenAbsolutes {
    let container: LayoutID
    let depth: OpenDepth
    let boxes: [LayoutID]
    private var next: Int = 0

    init(container: LayoutID, depth: OpenDepth, boxes: [LayoutID]) {
        self.container = container
        self.depth = depth
        self.boxes = boxes
    }

    mutating func popNext() -> LayoutID? {
        guard next < boxes.count else { return nil }
        defer { next += 1 }
        return boxes[next]
    }
}
