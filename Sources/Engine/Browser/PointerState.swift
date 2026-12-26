// MARK: - PointerState

struct PointerState {
    var pendingMove: MouseInput?
    var over: PointerTarget?
    var pressed: PointerTarget?
    var sendsMouseEvents: Bool = true

    @MainActor
    func nodes(in frame: Frame) -> [NodeID] {
        return [over, pressed].compactMap({ $0 }).filter({ $0.frame === frame }).map(\.node)
    }
}

// MARK: - PointerTarget

struct PointerTarget {
    private(set) weak var frame: Frame?
    private weak var dom: DOMTree?
    let node: NodeID
    let position: Point

    @MainActor
    init(frame: Frame, node: NodeID, position: Point) {
        self.frame = frame
        self.dom = frame.dom
        self.node = node
        self.position = position
    }

    @MainActor
    var liveFrame: Frame? {
        guard let frame, frame.dom === dom, frame.dom.isConnected(node), frame.js != nil else { return nil }
        return frame
    }
}
