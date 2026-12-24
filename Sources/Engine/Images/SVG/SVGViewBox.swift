import Foundation

// MARK: - SVGViewBox

struct SVGViewBox: Sendable {
    let area: Rect
    let keepsAspectRatio: Bool

    var isEmpty: Bool { area.isEmpty }

    // SVG 2 §8.6: a negative width or height invalidates the attribute.
    init?(_ text: String?) {
        guard let text: String else { return nil }
        var scanner: SVGNumberScanner = SVGNumberScanner(text)
        var values: [CGFloat] = []
        scanner.skipWhitespace()
        while values.count < 4, let value: CGFloat = scanner.number() {
            values.append(value)
            if values.count < 4 { scanner.skipSeparator() }
        }
        scanner.skipWhitespace()
        guard values.count == 4, scanner.isAtEnd, values[2] >= 0, values[3] >= 0 else { return nil }
        self.area = Rect(origin: Point(x: values[0], y: values[1]), size: Size(width: values[2], height: values[3]))
        self.keepsAspectRatio = true
    }

    init(stretching size: Size) {
        self.area = Rect(origin: .zero, size: size)
        self.keepsAspectRatio = false
    }

    // SVG 2 §8.2, with the default "xMidYMid meet" of §8.7.
    func fit(on renderer: any Renderer, to rect: Rect) {
        var scale: Size = Size(width: rect.width / area.width, height: rect.height / area.height)
        if keepsAspectRatio {
            let smaller: CGFloat = min(scale.width, scale.height)
            scale = Size(width: smaller, height: smaller)
        }
        renderer.translateBy(x: rect.midX, y: rect.midY)
        renderer.scaleBy(x: scale.width, y: scale.height)
        renderer.translateBy(x: -area.midX, y: -area.midY)
    }
}
