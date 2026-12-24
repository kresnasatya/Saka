import Foundation

// MARK: - SVGArc

struct SVGArc {
    let radii: Size
    let rotation: CGFloat
    let isLarge: Bool
    let isClockwise: Bool

    // SVG 2 §9.5.1: equal endpoints draw nothing, and a zero radius draws a line.
    func append(to path: inout BrowserPath, from start: Point, to end: Point) {
        guard start != end else { return }
        guard radii.width > 0, radii.height > 0, let sweep: Sweep = sweep(from: start, to: end) else {
            path.addLine(to: end)
            return
        }
        let count: Int = max(1, Int((abs(sweep.extent) / (.pi / 2)).rounded(.up)))
        let step: CGFloat = sweep.extent / CGFloat(count)
        let reach: CGFloat = 4 / 3 * tan(step / 4)
        for part: Int in 0..<count {
            let from: CGFloat = sweep.start + CGFloat(part) * step
            let to: CGFloat = from + step
            path.addCurve(
                to: part == count - 1 ? end : sweep.point(cos(to), sin(to)),
                control1: sweep.point(cos(from) - reach * sin(from), sin(from) + reach * cos(from)),
                control2: sweep.point(cos(to) + reach * sin(to), sin(to) - reach * cos(to))
            )
        }
    }

    // MARK: - Center form

    private struct Sweep {
        let ellipse: AffineTransform
        let start: CGFloat
        let extent: CGFloat

        func point(_ x: CGFloat, _ y: CGFloat) -> Point {
            Point(
                x: ellipse.m11 * x + ellipse.m21 * y + ellipse.tX,
                y: ellipse.m12 * x + ellipse.m22 * y + ellipse.tY
            )
        }
    }

    // SVG 2 §B.2.4, with the radius correction of §B.2.5.
    private func sweep(from start: Point, to end: Point) -> Sweep? {
        let cosine: CGFloat = cos(rotation)
        let sine: CGFloat = sin(rotation)
        let half: Point = Point(x: (start.x - end.x) / 2, y: (start.y - end.y) / 2)
        let unit: Point = Point(
            x: (cosine * half.x + sine * half.y) / radii.width,
            y: (cosine * half.y - sine * half.x) / radii.height
        )
        let distance: CGFloat = unit.x * unit.x + unit.y * unit.y
        let growth: CGFloat = max(1, distance.squareRoot())
        let side: CGFloat = isLarge == isClockwise ? -1 : 1
        let offset: CGFloat = side * max(0, 1 / distance - 1).squareRoot()
        let center: Point = Point(x: offset * unit.y, y: -offset * unit.x)

        let startAngle: CGFloat = atan2(unit.y - center.y, unit.x - center.x)
        let endAngle: CGFloat = atan2(-unit.y - center.y, -unit.x - center.x)
        var extent: CGFloat = endAngle - startAngle
        if isClockwise, extent < 0 { extent += 2 * .pi }
        if !isClockwise, extent > 0 { extent -= 2 * .pi }

        let width: CGFloat = radii.width * growth
        let height: CGFloat = radii.height * growth
        let ellipse: AffineTransform = AffineTransform(
            m11: cosine * width, m12: sine * width,
            m21: -sine * height, m22: cosine * height,
            tX: (start.x + end.x) / 2 + cosine * center.x * width - sine * center.y * height,
            tY: (start.y + end.y) / 2 + sine * center.x * width + cosine * center.y * height
        )
        guard [ellipse.m11, ellipse.m12, ellipse.m21, ellipse.m22, ellipse.tX, ellipse.tY, extent].allSatisfy(\.isFinite)
        else { return nil }
        return Sweep(ellipse: ellipse, start: startAngle, extent: extent)
    }
}
