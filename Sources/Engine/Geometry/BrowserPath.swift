import Foundation

// MARK: - BrowserPath

public struct BrowserPath: Equatable, Sendable {
    package enum Element: Equatable, Sendable {
        case move(to: Point)
        case line(to: Point)
        case curve(to: Point, control1: Point, control2: Point)
        case close
    }

    package private(set) var elements: [Element] = []
    package var fillRule: FillRule = .nonZero

    package init() {}

    init(rect: Rect) {
        elements = [
            .move(to: Point(x: rect.left, y: rect.top)),
            .line(to: Point(x: rect.right, y: rect.top)),
            .line(to: Point(x: rect.right, y: rect.bottom)),
            .line(to: Point(x: rect.left, y: rect.bottom)),
            .close,
        ]
    }

    package mutating func move(to point: Point) {
        elements.append(.move(to: point))
    }

    package mutating func addLine(to point: Point) {
        elements.append(.line(to: point))
    }

    package mutating func addCurve(to point: Point, control1: Point, control2: Point) {
        elements.append(.curve(to: point, control1: control1, control2: control2))
    }

    package mutating func closeSubpath() {
        elements.append(.close)
    }
}

// MARK: - Transforming

extension BrowserPath {
    mutating func append(_ other: BrowserPath) {
        elements.append(contentsOf: other.elements)
    }

    func transformed(by transform: AffineTransform) -> BrowserPath {
        guard transform != .identity else { return self }
        var path: BrowserPath = self
        path.elements = elements.map({ (element: Element) -> Element in
            switch element {
            case .move(let point): return .move(to: point.transformed(by: transform))
            case .line(let point): return .line(to: point.transformed(by: transform))
            case .curve(let point, let control1, let control2):
                return .curve(
                    to: point.transformed(by: transform),
                    control1: control1.transformed(by: transform),
                    control2: control2.transformed(by: transform)
                )
            case .close: return .close
            }
        })
        return path
    }
}

extension Point {
    func transformed(by transform: AffineTransform) -> Point {
        return Point(
            x: transform.m11 * x + transform.m21 * y + transform.tX,
            y: transform.m12 * x + transform.m22 * y + transform.tY
        )
    }
}

// MARK: - Bounds

extension BrowserPath {
    var bounds: Rect? {
        var bounds: Rect? = nil
        var current: Point = .zero
        var start: Point = .zero
        func include(_ point: Point) {
            let spot: Rect = Rect(left: point.x, top: point.y, right: point.x, bottom: point.y)
            bounds = bounds?.union(spot) ?? spot
        }
        for element: Element in elements {
            switch element {
            case .move(let point):
                start = point
                current = point
                include(point)
            case .line(let point):
                current = point
                include(point)
            case .curve(let point, let control1, let control2):
                let x: CubicAxis = CubicAxis(p0: current.x, p1: control1.x, p2: control2.x, p3: point.x)
                let y: CubicAxis = CubicAxis(p0: current.y, p1: control1.y, p2: control2.y, p3: point.y)
                for t: CGFloat in x.turns + y.turns {
                    include(Point(x: x.value(at: t), y: y.value(at: t)))
                }
                current = point
                include(point)
            case .close:
                current = start
            }
        }
        return bounds
    }
}

private struct CubicAxis {
    let p0: CGFloat
    let p1: CGFloat
    let p2: CGFloat
    let p3: CGFloat

    func value(at t: CGFloat) -> CGFloat {
        let u: CGFloat = 1 - t
        let first: CGFloat = u * u * u * p0 + 3 * u * u * t * p1
        let second: CGFloat = 3 * u * t * t * p2 + t * t * t * p3
        return first + second
    }

    var turns: [CGFloat] {
        let a: CGFloat = p3 - 3 * p2 + 3 * p1 - p0
        let b: CGFloat = 2 * (p2 - 2 * p1 + p0)
        let c: CGFloat = p1 - p0
        let roots: [CGFloat]
        if abs(a) <= 1e-9 * max(abs(b), abs(c)) {
            roots = b == 0 ? [] : [-c / b]
        } else {
            let discriminant: CGFloat = b * b - 4 * a * c
            guard discriminant >= 0 else { return [] }
            let root: CGFloat = discriminant.squareRoot()
            roots = [(-b + root) / (2 * a), (-b - root) / (2 * a)]
        }
        return roots.filter({ $0 > 0 && $0 < 1 })
    }
}
