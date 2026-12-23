import Foundation

// MARK: - CanvasTransform
struct CanvasTransform {
    private(set) var matrix: AffineTransform

    static let identity: CanvasTransform = CanvasTransform(matrix: .identity)

    var isIdentity: Bool { matrix == .identity }

    func translated(x: CGFloat, y: CGFloat) -> CanvasTransform {
        CanvasTransform(matrix: AffineTransform(translationByX: x, byY: y)).concatenating(self)
    }

    func scaled(x: CGFloat, y: CGFloat) -> CanvasTransform {
        CanvasTransform(matrix: AffineTransform(scaleByX: x, byY: y)).concatenating(self)
    }

    func rotated(by angle: CGFloat) -> CanvasTransform {
        CanvasTransform(matrix: AffineTransform(rotationByRadians: angle)).concatenating(self)
    }

    func concatenating(_ other: CanvasTransform) -> CanvasTransform {
        var product: AffineTransform = matrix
        product.append(other.matrix)
        return CanvasTransform(matrix: product)
    }
}
