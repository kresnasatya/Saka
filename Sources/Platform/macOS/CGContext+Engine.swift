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
