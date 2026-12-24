import Foundation

// MARK: - SVGPaint

enum SVGPaint {
    case none
    case inherit
    case color(BrowserColor)
    case server(id: String, fallback: BrowserColor?)

    static let black: BrowserColor = BrowserColor(red: 0, green: 0, blue: 0)

    // SVG 2 §13.2: a color or none after a paint server is used when the server is not valid.
    init?(_ text: String) {
        let value: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let reference: SVGReference = SVGReference(value) {
            var fallback: BrowserColor? = nil
            if case .color(let color)? = SVGPaint(reference.rest) { fallback = color }
            self = .server(id: reference.id, fallback: fallback)
            return
        }
        switch value.lowercased() {
        case "none": self = .none
        case "inherit": self = .inherit
        case "currentcolor": self = .color(Self.black)
        default:
            guard let color: BrowserColor = BrowserColor.parse(value) else { return nil }
            self = .color(color)
        }
    }
}

extension BrowserColor {
    func faded(by opacity: CGFloat) -> BrowserColor {
        return BrowserColor(red: red, green: green, blue: blue, alpha: alpha * Double(opacity))
    }
}
