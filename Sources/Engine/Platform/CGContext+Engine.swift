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

    func concatenate(_ transform: CanvasTransform) {
        let matrix: AffineTransform = transform.matrix
        concatenate(CGAffineTransform(
            a: matrix.m11,
            b: matrix.m12,
            c: matrix.m21,
            d: matrix.m22,
            tx: matrix.tX,
            ty: matrix.tY
        ))
    }
}

extension BrowserColor {
    public var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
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
