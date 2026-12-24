import Foundation

// MARK: - SVGGradient

struct SVGGradient {
    enum Fill {
        case color(BrowserColor)
        case gradient(BrowserGradient, transform: AffineTransform)
    }

    private static let names: Set<String> = ["linearGradient", "radialGradient"]

    private let isRadial: Bool
    private let attributes: [String: String]
    private let stops: [BrowserGradient.Stop]

    // SVG 2 §14.1.1: href names a template whose attributes and stops fill in what is missing.
    init?(id: String, in document: SVGDocument, styles: SVGStylesheet) {
        guard var index: Int = document.ids[id], Self.names.contains(document.elements[index].name) else { return nil }
        var attributes: [String: String] = document.elements[index].attributes
        var stops: [BrowserGradient.Stop] = Self.stops(of: index, in: document, styles: styles)
        var visited: Set<Int> = [index]
        self.isRadial = document.elements[index].name == "radialGradient"
        while let next: Int = Self.template(of: document.elements[index].attributes, in: document), visited.insert(next).inserted {
            index = next
            attributes.merge(document.elements[index].attributes, uniquingKeysWith: { (own: String, _: String) in own })
            if stops.isEmpty { stops = Self.stops(of: index, in: document, styles: styles) }
        }
        self.attributes = attributes
        self.stops = stops
    }

    private static func template(of attributes: [String: String], in document: SVGDocument) -> Int? {
        guard let target: String = attributes["href"] ?? attributes["xlink:href"], target.hasPrefix("#"),
            let index: Int = document.ids[String(target.dropFirst())], names.contains(document.elements[index].name)
        else { return nil }
        return index
    }

    // MARK: - Stops

    // SVG 2 §14.2.4.3: offsets are clamped to 0...1 and never smaller than the one before.
    private static func stops(of index: Int, in document: SVGDocument, styles: SVGStylesheet) -> [BrowserGradient.Stop] {
        var stops: [BrowserGradient.Stop] = []
        for child: Int in document.children(of: index) where document.elements[child].name == "stop" {
            let properties: [String: String] = styles.properties(of: child, in: document)
            var color: BrowserColor = SVGPaint.black
            if case .color(let parsed)? = properties["stop-color"].flatMap({ SVGPaint($0) }) { color = parsed }
            stops.append(BrowserGradient.Stop(
                offset: max(SVGLength.fraction(properties["offset"]) ?? 0, stops.last?.offset ?? 0),
                color: color.faded(by: SVGLength.fraction(properties["stop-opacity"]) ?? 1)
            ))
        }
        return stops
    }

    // MARK: - Fill

    func fill(for box: Rect, viewport: Size, opacity: CGFloat) -> Fill? {
        let stops: [BrowserGradient.Stop] = stops.map({
            BrowserGradient.Stop(offset: $0.offset, color: $0.color.faded(by: opacity))
        })
        guard let last: BrowserGradient.Stop = stops.last else { return nil }
        let usesBox: Bool = attributes["gradientUnits"] != "userSpaceOnUse"
        var transform: AffineTransform = SVGTransformList.parse(attributes["gradientTransform"])
        if usesBox {
            // SVG 2 §8.11: a box without a width or a height gives the gradient nothing to fill.
            guard box.width > 0, box.height > 0 else { return nil }
            transform = transform.followed(by: AffineTransform(
                m11: box.width, m12: 0, m21: 0, m22: box.height, tX: box.left, tY: box.top
            ))
        }
        let basis: Size = usesBox ? Size(width: 1, height: 1) : viewport
        guard stops.count > 1, let shape: BrowserGradient.Shape = isRadial ? radial(basis) : linear(basis) else {
            return .color(last.color)
        }
        return .gradient(BrowserGradient(shape: shape, stops: stops), transform: transform)
    }

    private func value(_ name: String, _ basis: CGFloat) -> CGFloat? {
        return SVGLength.coordinate(attributes[name], percentOf: basis)
    }

    // SVG 2 §14.2.2.1
    private func linear(_ basis: Size) -> BrowserGradient.Shape? {
        let start: Point = Point(x: value("x1", basis.width) ?? 0, y: value("y1", basis.height) ?? 0)
        let end: Point = Point(x: value("x2", basis.width) ?? basis.width, y: value("y2", basis.height) ?? 0)
        return start == end ? nil : .linear(start: start, end: end)
    }

    // SVG 2 §14.2.3.1, with the percentages of §8.9.
    private func radial(_ basis: Size) -> BrowserGradient.Shape? {
        let diagonal: CGFloat = ((basis.width * basis.width + basis.height * basis.height) / 2).squareRoot()
        let radius: CGFloat = value("r", diagonal).flatMap({ $0 < 0 ? nil : $0 }) ?? diagonal / 2
        guard radius > 0 else { return nil }
        let center: Point = Point(x: value("cx", basis.width) ?? basis.width / 2, y: value("cy", basis.height) ?? basis.height / 2)
        return .radial(
            start: Point(x: value("fx", basis.width) ?? center.x, y: value("fy", basis.height) ?? center.y),
            startRadius: max(0, value("fr", diagonal) ?? 0),
            end: center,
            endRadius: radius
        )
    }
}
