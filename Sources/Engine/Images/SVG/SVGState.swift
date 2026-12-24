import Foundation

// MARK: - SVGState

struct SVGState {
    var fill: SVGFillStyle = SVGFillStyle(paint: .color(SVGPaint.black), opacity: 1, rule: .nonZero)
    var opacity: CGFloat = 1
    var placement: SVGPlacement = SVGPlacement(transform: .identity, clip: nil)

    // SVG 2 §13.4: the fill properties are inherited. Opacity is not, so Saka multiplies the
    // opacity of each group into its shapes.
    func entering(_ properties: [String: String]) -> SVGState {
        var state: SVGState = self
        if let paint: SVGPaint = properties["fill"].flatMap({ SVGPaint($0) }) {
            if case .inherit = paint {} else { state.fill.paint = paint }
        }
        state.fill.opacity = SVGLength.fraction(properties["fill-opacity"]) ?? fill.opacity
        state.fill.rule = SVGFillStyle.rule(properties["fill-rule"]) ?? fill.rule
        state.opacity *= SVGLength.fraction(properties["opacity"]) ?? 1
        state.placement.transform = SVGTransformList.parse(properties["transform"]).followed(by: placement.transform)
        return state
    }
}

// MARK: - SVGFillStyle

struct SVGFillStyle {
    var paint: SVGPaint
    var opacity: CGFloat
    var rule: FillRule

    // SVG 2 §13.4.2
    static func rule(_ text: String?) -> FillRule? {
        switch text?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "nonzero": return .nonZero
        case "evenodd": return .evenOdd
        default: return nil
        }
    }
}

// MARK: - SVGPlacement

struct SVGPlacement {
    var transform: AffineTransform
    var clip: Int?
}
