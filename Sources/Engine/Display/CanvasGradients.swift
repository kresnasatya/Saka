// MARK: - CanvasGradients

struct CanvasGradients {
    private var made: [Int: CanvasGradient] = [:]
    private var nextID: Int = 1

    subscript(id: Int) -> CanvasGradient? { made[id] }

    mutating func add(_ shape: BrowserGradient.Shape) -> Int {
        let id: Int = nextID
        nextID += 1
        made[id] = CanvasGradient(id: id, shape: shape)
        return id
    }
}
