import Foundation

enum AnimatedValue: Equatable {
    case number(Double)
    case length(CGFloat)
    case color(BrowserColor)
    case transform(Point)

    init?(css: String, property: StyleProperty) {
        switch property {
        case .opacity:
            guard let v = Double(css) else { return nil }
            self = .number(v)
        case .width, .height, .fontSize:
            guard css.hasSuffix("px"), let v = Double(css.dropLast(2)) else { return nil }
            self = .length(CGFloat(v))
        case .backgroundColor:
            guard let c = BrowserColor.parse(css) else { return nil }
            self = .color(c)
        case .transform:
            // CSS Transforms 1 §9: "none" is interpolated as the identity transform.
            guard let point: Point = css == "none" ? .zero : CSSValueParser.transform(css) else { return nil }
            self = .transform(point)
        default:
            return nil
        }
    }
}
