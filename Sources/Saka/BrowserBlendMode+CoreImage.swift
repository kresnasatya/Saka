import Engine

extension BrowserBlendMode {
    var compositingFilterName: String? {
        switch self {
        case .normal, .destinationIn: return nil
        case .multiply: return "CIMultiplyBlendMode"
        case .difference: return "CIDifferenceBlendMode"
        }
    }
}
