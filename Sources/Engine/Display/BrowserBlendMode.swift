public enum BrowserBlendMode: String, CaseIterable, Sendable {
    case normal
    case multiply
    case difference
    case destinationIn
}

// MARK: - CSS Value

func browserBlendMode(_ css: String?) -> BrowserBlendMode? {
    switch css {
    case "multiply": return .multiply
    case "difference": return .difference
    case "destination-in": return .destinationIn
    default: return nil
    }
}

extension BrowserBlendMode {
    var blendsInWindow: Bool {
        switch self {
        case .normal, .destinationIn: return false
        case .multiply, .difference: return true
        }
    }
}
