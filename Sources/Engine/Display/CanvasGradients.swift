// MARK: - CanvasGradients

struct CanvasGradients {
    private var made: [Int: CanvasGradient] = [:]
    private var nextID: Int = 1

    subscript(id: Int) -> CanvasGradient? { made[id] }

    // HTML §4.12.5.1.10: a change to a gradient after it was set as a style affects what is filled or stroked after it.
    func current(_ paint: CanvasPaint) -> CanvasPaint {
        guard case .gradient(let known) = paint, let gradient: CanvasGradient = made[known.id] else { return paint }
        return .gradient(gradient)
    }

    mutating func addStop(_ stop: CanvasGradientStop, to id: Int) {
        made[id]?.addStop(stop)
    }

    mutating func add(_ shape: BrowserGradient.Shape) -> Int {
        let id: Int = nextID
        nextID += 1
        made[id] = CanvasGradient(id: id, shape: shape)
        return id
    }
}
