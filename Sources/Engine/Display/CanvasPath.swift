import Foundation

// MARK: - CanvasPath

// HTML §4.12.5.1.6: each point takes the transform of the moment it is added.
struct CanvasPath {
    private(set) var shape: BrowserPath = BrowserPath()
    private var start: Point?
    private var current: Point?

    mutating func move(to point: Point) {
        shape.move(to: point)
        start = point
        current = point
    }

    mutating func addLine(to point: Point) {
        guard current != nil else { return move(to: point) }
        shape.addLine(to: point)
        current = point
    }

    mutating func addQuadratic(to point: Point, control: Point) {
        let from: Point = begin(at: control)
        let third: (Point) -> Point = { (end: Point) -> Point in Point(x: end.x + (control.x - end.x) * 2 / 3, y: end.y + (control.y - end.y) * 2 / 3) }
        addCurve(to: point, control1: third(from), control2: third(point))
    }

    mutating func addCurve(to point: Point, control1: Point, control2: Point) {
        _ = begin(at: control1)
        shape.addCurve(to: point, control1: control1, control2: control2)
        current = point
    }

    mutating func close() {
        guard let start: Point else { return }
        shape.closeSubpath()
        current = start
    }

    mutating func addRect(_ rect: Rect, transform: AffineTransform) {
        let corners: [Point] = [(rect.left, rect.top), (rect.right, rect.top), (rect.right, rect.bottom), (rect.left, rect.bottom)].map({ Point(x: $0.0, y: $0.1).transformed(by: transform) })
        move(to: corners[0])
        for corner: Point in corners.dropFirst() { addLine(to: corner) }
        close()
        move(to: corners[0])
    }

    mutating func addArc(_ arc: CanvasArc, transform: AffineTransform) {
        let place: AffineTransform = arc.placement(in: transform)
        addLine(to: arc.point(at: arc.start).transformed(by: place))
        for part: CanvasArc.Curve in arc.curves {
            addCurve(to: part.end.transformed(by: place), control1: part.control1.transformed(by: place), control2: part.control2.transformed(by: place))
        }
    }

    // HTML §4.12.5.1.6 "ensure there is a subpath"
    private mutating func begin(at point: Point) -> Point {
        if let current: Point { return current }
        move(to: point)
        return point
    }
}
