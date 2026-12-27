// MARK: - CanvasDrawing

// HTML §4.12.5.1.3: the drawing state, the states below it on the stack, and the current path, which is not part of them.
struct CanvasDrawing {
    var state: CanvasState = CanvasState()
    var path: CanvasPath = CanvasPath()
    private var saved: [CanvasState] = []

    mutating func save() {
        saved.append(state)
    }

    mutating func restore() {
        if let previous: CanvasState = saved.popLast() { state = previous }
    }
}
