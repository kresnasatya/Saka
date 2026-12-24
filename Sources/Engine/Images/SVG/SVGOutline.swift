import Foundation

// MARK: - SVGOutline

enum SVGOutline {
    static let shapeNames: Set<String> = ["path", "rect", "polygon"]

    static func path(of name: String, properties: [String: String], viewport: Size) -> BrowserPath? {
        switch name {
        case "path": return properties["d"].map({ SVGPathParser.parse($0) })
        case "rect": return rect(properties, viewport: viewport)
        case "polygon": return properties["points"].map({ polygon($0) })
        default: return nil
        }
    }

    // SVG 2 §10.2: a missing or zero side draws nothing, one radius sets the other, and
    // neither may be more than half of its side.
    private static func rect(_ properties: [String: String], viewport: Size) -> BrowserPath? {
        func value(_ name: String, _ basis: CGFloat) -> CGFloat? {
            SVGLength.coordinate(properties[name], percentOf: basis)
        }
        guard let width: CGFloat = value("width", viewport.width), let height: CGFloat = value("height", viewport.height),
            width > 0, height > 0
        else { return nil }
        let origin: Point = Point(x: value("x", viewport.width) ?? 0, y: value("y", viewport.height) ?? 0)
        let area: Rect = Rect(origin: origin, size: Size(width: width, height: height))
        let rx: CGFloat? = value("rx", viewport.width).flatMap({ $0 < 0 ? nil : $0 })
        let ry: CGFloat? = value("ry", viewport.height).flatMap({ $0 < 0 ? nil : $0 })
        let radii: Size = Size(width: min(rx ?? ry ?? 0, width / 2), height: min(ry ?? rx ?? 0, height / 2))
        guard radii.width > 0, radii.height > 0 else { return BrowserPath(rect: area) }
        return rounded(area, radii: radii)
    }

    private static func rounded(_ area: Rect, radii: Size) -> BrowserPath {
        let corner: SVGArc = SVGArc(radii: radii, rotation: 0, isLarge: false, isClockwise: true)
        var pen: SVGPathPen = SVGPathPen()
        pen.move(to: Point(x: area.left + radii.width, y: area.top))
        pen.line(to: Point(x: area.right - radii.width, y: area.top))
        pen.arc(corner, to: Point(x: area.right, y: area.top + radii.height))
        pen.line(to: Point(x: area.right, y: area.bottom - radii.height))
        pen.arc(corner, to: Point(x: area.right - radii.width, y: area.bottom))
        pen.line(to: Point(x: area.left + radii.width, y: area.bottom))
        pen.arc(corner, to: Point(x: area.left, y: area.bottom - radii.height))
        pen.line(to: Point(x: area.left, y: area.top + radii.height))
        pen.arc(corner, to: Point(x: area.left + radii.width, y: area.top))
        pen.close()
        return pen.path
    }

    // SVG 2 §10.7: an error in the points ends the shape there, like an error in path data.
    private static func polygon(_ points: String) -> BrowserPath {
        var scanner: SVGNumberScanner = SVGNumberScanner(points)
        var path: BrowserPath = BrowserPath()
        scanner.skipWhitespace()
        while let x: CGFloat = scanner.number() {
            scanner.skipSeparator()
            guard let y: CGFloat = scanner.number() else { break }
            scanner.skipSeparator()
            let point: Point = Point(x: x, y: y)
            path.elements.isEmpty ? path.move(to: point) : path.addLine(to: point)
        }
        if !path.elements.isEmpty { path.closeSubpath() }
        return path
    }
}
