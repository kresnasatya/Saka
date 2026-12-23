import Foundation

// MARK: - RoundedRectPath

package func roundedRectPath(rect: Rect, radii: CornerRadii) -> BrowserPath {
    let resolved: CornerRadii = radii.resolved(in: rect)
    if resolved.isZero {
        return BrowserPath(rect: rect)
    }
    return perCornerRoundedRectPath(rect: rect, radii: resolved)
}

let quarterArcKappa: CGFloat = (4.0 / 3.0) * (2.0.squareRoot() - 1.0)

private func perCornerRoundedRectPath(rect: Rect, radii: CornerRadii) -> BrowserPath {
    guard let tl = radii.topLeft.px, let tr = radii.topRight.px,
        let br = radii.bottomRight.px, let bl = radii.bottomLeft.px
    else { return BrowserPath(rect: rect) }

    let x0: CGFloat = rect.left
    let y0: CGFloat = rect.top
    let x1: CGFloat = rect.right
    let y1: CGFloat = rect.bottom
    let k: CGFloat = quarterArcKappa
    var path: BrowserPath = BrowserPath()

    path.move(to: Point(x: x0 + tl.horizontal, y: y0))

    path.addLine(to: Point(x: x1 - tr.horizontal, y: y0))
    path.addCurve(
        to: Point(x: x1, y: y0 + tr.vertical),
        control1: Point(x: x1 - tr.horizontal + k * tr.horizontal, y: y0),
        control2: Point(x: x1, y: y0 + tr.vertical - k * tr.vertical)
    )

    path.addLine(to: Point(x : x1, y: y1 - br.vertical))
    path.addCurve(
        to: Point(x: x1 - br.horizontal, y: y1),
        control1: Point(x: x1, y: y1 - br.vertical + k * br.vertical),
        control2: Point(x: x1 - br.horizontal + k * br.horizontal, y: y1)
    )

    path.addLine(to: Point(x: x0 + bl.horizontal, y: y1))
    path.addCurve(
        to: Point(x: x0, y: y1 - bl.vertical),
        control1: Point(x : x0 + bl.horizontal - k * bl.horizontal, y: y1),
        control2: Point(x: x0, y: y1 - bl.vertical + k * bl.vertical)
    )

    path.addLine(to: Point(x: x0, y: y0 + tl.vertical))
    path.addCurve(
        to: Point(x: x0 + tl.horizontal, y: y0),
        control1: Point(x: x0, y: y0 + tl.vertical - k * tl.vertical),
        control2: Point(x: x0 + tl.horizontal - k * tl.horizontal, y: y0)
    )

    path.closeSubpath()
    return path
}
