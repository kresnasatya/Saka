import Foundation

// MARK: - CanvasArc

// HTML §4.12.5.1.6 "ellipse method steps". The curves are those of a circle of size 1, which the placement turns into the ellipse.
struct CanvasArc {
    typealias Curve = (end: Point, control1: Point, control2: Point)

    let center: Point
    let radii: Size
    let rotation: CGFloat
    private let angles: (start: CGFloat, sweep: CGFloat)

    init?(_ numbers: [Double], isCounterclockwise: Bool) {
        guard numbers.count == 7 else { return nil }
        self.center = Point(x: CGFloat(numbers[0]), y: CGFloat(numbers[1]))
        self.radii = Size(width: CGFloat(numbers[2]), height: CGFloat(numbers[3]))
        self.rotation = CGFloat(numbers[4])
        let start: CGFloat = CGFloat(numbers[5])
        self.angles = (start: start, sweep: Self.sweep(CGFloat(numbers[6]) - start, isCounterclockwise: isCounterclockwise))
    }

    var start: CGFloat { angles.start }

    var curves: [Curve] {
        let count: Int = Int((abs(angles.sweep) / (.pi / 2)).rounded(.up))
        guard count > 0 else { return [] }
        let step: CGFloat = angles.sweep / CGFloat(count)
        let reach: CGFloat = 4 / 3 * tan(step / 4)
        return (0..<count).map({ (index: Int) -> Curve in
            let from: Point = point(at: angles.start + step * CGFloat(index))
            let end: Point = point(at: angles.start + step * CGFloat(index + 1))
            return (end: end, control1: Point(x: from.x - reach * from.y, y: from.y + reach * from.x), control2: Point(x: end.x + reach * end.y, y: end.y - reach * end.x))
        })
    }

    func point(at angle: CGFloat) -> Point {
        return Point(x: cos(angle), y: sin(angle))
    }

    func placement(in transform: AffineTransform) -> AffineTransform {
        var place: AffineTransform = AffineTransform(scaleByX: radii.width, byY: radii.height)
        place.append(AffineTransform(rotationByRadians: rotation))
        place.append(AffineTransform(translationByX: center.x, byY: center.y))
        place.append(transform)
        return place
    }

    private static func sweep(_ distance: CGFloat, isCounterclockwise: Bool) -> CGFloat {
        let turn: CGFloat = 2 * .pi
        let forward: CGFloat = isCounterclockwise ? -distance : distance
        guard forward < turn else { return isCounterclockwise ? -turn : turn }
        let rest: CGFloat = forward.truncatingRemainder(dividingBy: turn)
        let part: CGFloat = rest < 0 ? rest + turn : rest
        return isCounterclockwise ? -part : part
    }
}
