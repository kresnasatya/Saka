import Foundation

// MARK: - SVGTransformList

enum SVGTransformList {
    private static let largestFactor: CGFloat = 1e100

    // SVG 2 §8.5: the functions apply from right to left, and an invalid list is ignored.
    static func parse(_ text: String?) -> AffineTransform {
        guard let text: String else { return .identity }
        var scanner: SVGNumberScanner = SVGNumberScanner(text)
        var total: AffineTransform = .identity
        scanner.skipWhitespace()
        while !scanner.isAtEnd {
            let name: String = scanner.letters()
            guard let arguments: [CGFloat] = arguments(&scanner), let next: AffineTransform = function(name, arguments) else {
                return .identity
            }
            total = next.followed(by: total)
            scanner.skipSeparator()
        }
        return total
    }

    static func isDrawable(_ transform: AffineTransform) -> Bool {
        return [transform.m11, transform.m12, transform.m21, transform.m22, transform.tX, transform.tY]
            .allSatisfy({ abs($0) <= largestFactor })
    }

    private static func arguments(_ scanner: inout SVGNumberScanner) -> [CGFloat]? {
        scanner.skipWhitespace()
        guard scanner.byte() == UInt8(ascii: "(") else { return nil }
        scanner.skipWhitespace()
        var values: [CGFloat] = []
        while scanner.isAtNumber {
            guard let value: CGFloat = scanner.number() else { return nil }
            values.append(value)
            if scanner.skipSeparator(), !scanner.isAtNumber { return nil }
        }
        return scanner.byte() == UInt8(ascii: ")") ? values : nil
    }

    private static func function(_ name: String, _ values: [CGFloat]) -> AffineTransform? {
        switch (name, values.count) {
        case ("matrix", 6):
            return AffineTransform(m11: values[0], m12: values[1], m21: values[2], m22: values[3], tX: values[4], tY: values[5])
        case ("translate", 1), ("translate", 2):
            return AffineTransform(translationByX: values[0], byY: values.count == 2 ? values[1] : 0)
        case ("scale", 1), ("scale", 2):
            return AffineTransform(scaleByX: values[0], byY: values.count == 2 ? values[1] : values[0])
        case ("rotate", 1):
            return AffineTransform(rotationByDegrees: values[0])
        case ("rotate", 3):
            return AffineTransform(translationByX: -values[1], byY: -values[2])
                .followed(by: AffineTransform(rotationByDegrees: values[0]))
                .followed(by: AffineTransform(translationByX: values[1], byY: values[2]))
        case ("skewX", 1):
            return AffineTransform(m11: 1, m12: 0, m21: tan(values[0] * .pi / 180), m22: 1, tX: 0, tY: 0)
        case ("skewY", 1):
            return AffineTransform(m11: 1, m12: tan(values[0] * .pi / 180), m21: 0, m22: 1, tX: 0, tY: 0)
        default:
            return nil
        }
    }
}

extension AffineTransform {
    func followed(by next: AffineTransform) -> AffineTransform {
        var product: AffineTransform = self
        product.append(next)
        return product
    }
}
