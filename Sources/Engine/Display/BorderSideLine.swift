import Foundation

// MARK: - BorderSideLine

package struct BorderSideLine: Sendable {
    let middle: ClipShape
    let side: BoxSide
    let startOverhang: CGFloat
    let endOverhang: CGFloat

    package var path: BrowserPath {
        var path: BrowserPath? = BrowserPath()
        walk(into: &path)
        return path ?? BrowserPath()
    }

    var length: CGFloat {
        var none: BrowserPath? = nil
        return walk(into: &none)
    }

    func translated(dx: CGFloat, dy: CGFloat) -> BorderSideLine {
        return BorderSideLine(
            middle: ClipShape(rect: middle.rect.translated(dx: dx, dy: dy), radii: middle.radii),
            side: side,
            startOverhang: startOverhang,
            endOverhang: endOverhang
        )
    }

    @discardableResult
    private func walk(into path: inout BrowserPath?) -> CGFloat {
        let corners: [MiddleCorner] = MiddleCorner.all(in: middle)
        let from: MiddleCorner = corners[side.rawValue]
        let to: MiddleCorner = corners[side.next.rawValue]
        let direction: Vector = unitVector(from: from.point, to: to.point)
        var length: CGFloat = 0

        if from.isRound {
            path?.move(to: from.before)
            from.addCurve(to: &path)
            length += from.arcLength
        } else {
            path?.move(to: moved(from.point, along: direction, by: -startOverhang))
            length += startOverhang
        }
        path?.addLine(to: to.before)
        length += distance(from.after, to.before)
        if to.isRound {
            to.addCurve(to: &path)
            length += to.arcLength
        } else if endOverhang > 0 {
            path?.addLine(to: moved(to.point, along: direction, by: endOverhang))
            length += endOverhang
        }
        return length
    }
}

// MARK: - MiddleCorner

private struct MiddleCorner {
    let point: Point
    let before: Point
    let after: Point

    var isRound: Bool { before != after }

    var arcLength: CGFloat {
        let a: CGFloat = distance(before, point)
        let b: CGFloat = distance(after, point)
        return CGFloat.pi / 4 * (3 * (a + b) - ((3 * a + b) * (a + 3 * b)).squareRoot())
    }

    func addCurve(to path: inout BrowserPath?) {
        path?.addCurve(
            to: after,
            control1: Point(
                x: before.x + quarterArcKappa * (point.x - before.x),
                y: before.y + quarterArcKappa * (point.y - before.y)
            ),
            control2: Point(
                x: after.x + quarterArcKappa * (point.x - after.x),
                y: after.y + quarterArcKappa * (point.y - after.y)
            )
        )
    }

    static func all(in shape: ClipShape) -> [MiddleCorner] {
        let rect: Rect = shape.rect
        let radii: CornerRadii = shape.radii.resolved(in: rect)

        func reach(_ corner: CornerRadius) -> (horizontal: CGFloat, vertical: CGFloat) {
            guard let px: (horizontal: CGFloat, vertical: CGFloat) = corner.px, px.horizontal > 0, px.vertical > 0 else {
                return (0, 0)
            }
            return px
        }

        let topLeft: (horizontal: CGFloat, vertical: CGFloat) = reach(radii.topLeft)
        let topRight: (horizontal: CGFloat, vertical: CGFloat) = reach(radii.topRight)
        let bottomRight: (horizontal: CGFloat, vertical: CGFloat) = reach(radii.bottomRight)
        let bottomLeft: (horizontal: CGFloat, vertical: CGFloat) = reach(radii.bottomLeft)
        return [
            MiddleCorner(
                point: Point(x: rect.left, y: rect.top),
                before: Point(x: rect.left, y: rect.top + topLeft.vertical),
                after: Point(x: rect.left + topLeft.horizontal, y: rect.top)
            ),
            MiddleCorner(
                point: Point(x: rect.right, y: rect.top),
                before: Point(x: rect.right - topRight.horizontal, y: rect.top),
                after: Point(x: rect.right, y: rect.top + topRight.vertical)
            ),
            MiddleCorner(
                point: Point(x: rect.right, y: rect.bottom),
                before: Point(x: rect.right, y: rect.bottom - bottomRight.vertical),
                after: Point(x: rect.right - bottomRight.horizontal, y: rect.bottom)
            ),
            MiddleCorner(
                point: Point(x: rect.left, y: rect.bottom),
                before: Point(x: rect.left + bottomLeft.horizontal, y: rect.bottom),
                after: Point(x: rect.left, y: rect.bottom - bottomLeft.vertical)
            ),
        ]
    }
}

// MARK: - Vector helpers

private func distance(_ a: Point, _ b: Point) -> CGFloat {
    return ((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)).squareRoot()
}

private func unitVector(from a: Point, to b: Point) -> Vector {
    let length: CGFloat = distance(a, b)
    guard length > 0 else { return Vector(dx: 0, dy: 0) }
    return Vector(dx: (b.x - a.x) / length, dy: (b.y - a.y) / length)
}

private func moved(_ point: Point, along direction: Vector, by amount: CGFloat) -> Point {
    return Point(x: point.x + direction.dx * amount, y: point.y + direction.dy * amount)
}
