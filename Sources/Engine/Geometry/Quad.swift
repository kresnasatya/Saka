import Foundation

// MARK: - Quad

public struct Quad: Equatable, Sendable {
    var a: Point
    var b: Point
    var c: Point
    var d: Point

    package var path: BrowserPath {
        var path: BrowserPath = BrowserPath()
        path.move(to: a)
        path.addLine(to: b)
        path.addLine(to: c)
        path.addLine(to: d)
        path.closeSubpath()
        return path
    }

    func translated(dx: CGFloat, dy: CGFloat) -> Quad {
        return Quad(
            a: Point(x: a.x + dx, y: a.y + dy),
            b: Point(x: b.x + dx, y: b.y + dy),
            c: Point(x: c.x + dx, y: c.y + dy),
            d: Point(x: d.x + dx, y: d.y + dy)
        )
    }
}
