import Foundation

// MARK: - SVGPathPen

struct SVGPathPen {
    enum Control {
        case none
        case cubic(Point)
        case quadratic(Point)
    }

    private(set) var path: BrowserPath = BrowserPath()
    private(set) var current: Point = .zero
    private var start: Point = .zero
    private var control: Control = .none

    // SVG 2 §9.5.2
    var smoothCubicControl: Point {
        guard case .cubic(let previous) = control else { return current }
        return mirrored(previous)
    }

    // SVG 2 §9.5.2
    var smoothQuadraticControl: Point {
        guard case .quadratic(let previous) = control else { return current }
        return mirrored(previous)
    }

    mutating func move(to point: Point) {
        path.move(to: point)
        start = point
        arrive(at: point, control: .none)
    }

    mutating func line(to point: Point) {
        path.addLine(to: point)
        arrive(at: point, control: .none)
    }

    mutating func cubic(to point: Point, control1: Point, control2: Point) {
        path.addCurve(to: point, control1: control1, control2: control2)
        arrive(at: point, control: .cubic(control2))
    }

    mutating func quadratic(to point: Point, control: Point) {
        path.addCurve(
            to: point,
            control1: Self.twoThirds(from: current, to: control),
            control2: Self.twoThirds(from: point, to: control)
        )
        arrive(at: point, control: .quadratic(control))
    }

    mutating func arc(_ arc: SVGArc, to point: Point) {
        arc.append(to: &path, from: current, to: point)
        arrive(at: point, control: .none)
    }

    mutating func close() {
        path.closeSubpath()
        arrive(at: start, control: .none)
    }

    private mutating func arrive(at point: Point, control: Control) {
        current = point
        self.control = control
    }

    private func mirrored(_ point: Point) -> Point {
        Point(x: 2 * current.x - point.x, y: 2 * current.y - point.y)
    }

    private static func twoThirds(from: Point, to: Point) -> Point {
        Point(x: from.x + (to.x - from.x) * 2 / 3, y: from.y + (to.y - from.y) * 2 / 3)
    }
}
