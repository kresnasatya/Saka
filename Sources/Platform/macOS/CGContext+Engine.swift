import Engine
import CoreGraphics
import Foundation

// MARK: - CGContext conversions

extension CGContext {
    func addPath(_ path: BrowserPath) {
        for element in path.elements {
            switch element {
            case .move(let point):
                move(to: point.cgPoint)
            case .line(let point):
                addLine(to: point.cgPoint)
            case .curve(let point, let control1, let control2):
                addCurve(to: point.cgPoint, control1: control1.cgPoint, control2: control2.cgPoint)
            case .close:
                closePath()
            }
        }
    }

    func drawGradient(_ gradient: BrowserGradient) {
        let colors: [CGColor] = gradient.stops.map({ $0.color.cgColor })
        guard let cgGradient: CGGradient = CGGradient(
            colorsSpace: BrowserColorSpace.sRGB.cgColorSpace,
            colors: colors as CFArray,
            locations: gradient.stops.map({ $0.offset })
        ) else { return }
        let options: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        switch gradient.shape {
        case .linear(let start, let end):
            drawLinearGradient(cgGradient, start: start.cgPoint, end: end.cgPoint, options: options)
        case .radial(let start, let startRadius, let end, let endRadius):
            drawRadialGradient(
                cgGradient,
                startCenter: start.cgPoint,
                startRadius: startRadius,
                endCenter: end.cgPoint,
                endRadius: endRadius,
                options: options
            )
        }
    }
}

extension BrowserPath {
    init(_ path: CGPath) {
        self.init()
        var result: BrowserPath = BrowserPath()
        var last: Point = Point(x: 0, y: 0)
        path.applyWithBlock({ (element: UnsafePointer<CGPathElement>) -> Void in
            let points: UnsafeMutablePointer<CGPoint> = element.pointee.points
            func point(_ index: Int) -> Point { Point(x: points[index].x, y: points[index].y) }
            switch element.pointee.type {
            case .moveToPoint:
                last = point(0)
                result.move(to: last)
            case .addLineToPoint:
                last = point(0)
                result.addLine(to: last)
            case .addQuadCurveToPoint:
                let control: Point = point(0)
                let end: Point = point(1)
                result.addCurve(to: end, control1: Self.twoThirds(from: last, to: control), control2: Self.twoThirds(from: end, to: control))
                last = end
            case .addCurveToPoint:
                last = point(2)
                result.addCurve(to: last, control1: point(0), control2: point(1))
            case .closeSubpath:
                result.closeSubpath()
            @unknown default:
                break
            }
        })
        self = result
    }

    private static func twoThirds(from start: Point, to end: Point) -> Point {
        return Point(x: start.x + (end.x - start.x) * 2 / 3, y: start.y + (end.y - start.y) * 2 / 3)
    }
}

extension AffineTransform {
    var cgAffineTransform: CGAffineTransform {
        CGAffineTransform(a: m11, b: m12, c: m21, d: m22, tx: tX, ty: tY)
    }
}

extension BrowserColor {
    public var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

extension FillRule {
    var cgFillRule: CGPathFillRule {
        switch self {
        case .nonZero: return .winding
        case .evenOdd: return .evenOdd
        }
    }
}

extension BrowserBlendMode {
    var cgBlendMode: CGBlendMode {
        switch self {
        case .normal: return .normal
        case .multiply: return .multiply
        case .difference: return .difference
        case .destinationIn: return .destinationIn
        }
    }
}
