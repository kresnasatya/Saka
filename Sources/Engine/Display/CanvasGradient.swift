import Foundation

// MARK: - CanvasGradient
struct CanvasGradient {
    let id: Int
    let shape: BrowserGradient.Shape
    private(set) var stops: [CanvasGradientStop] = []

    init(id: Int, shape: BrowserGradient.Shape) {
        self.id = id
        self.shape = shape
    }

    mutating func addStop(_ stop: CanvasGradientStop) {
        stops.append(stop)
    }

    func resolved() -> BrowserGradient? {
        guard stops.count >= 2 else { return nil }
        let sorted: [BrowserGradient.Stop] = stops
            .map({ BrowserGradient.Stop(offset: CGFloat(max(0, min(1, $0.offset))), color: BrowserColor(cssName: $0.color)) })
            .sorted(by: { $0.offset < $1.offset })
        return BrowserGradient(shape: shape, stops: sorted)
    }
}

// MARK: - CanvasGradientStop
struct CanvasGradientStop {
    let offset: Double
    let color: String
}
