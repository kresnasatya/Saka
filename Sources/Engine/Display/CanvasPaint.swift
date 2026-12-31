// MARK: - CanvasPaint
enum CanvasPaint {
    case color(String)
    case gradient(CanvasGradient)
}

let gradientMarker: String = "--gradient--"

extension CanvasPaint {
    var serialized: String {
        switch self {
            case .color(let value): return value
            case .gradient(let gradient): return "\(gradientMarker)\(gradient.id)"
        }
    }

    var solidColor: String {
        switch self {
            case .color(let value): return value
            case .gradient(let gradient): return gradient.stops.first?.color ?? "black"
        }
    }

    func resolved() -> RenderPaint? {
        switch self {
            case .color(let value): return .color(BrowserColor(cssName: value))
            case .gradient(let gradient): return gradient.resolved().map({ RenderPaint.gradient($0) })
        }
    }
}
