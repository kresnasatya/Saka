// MARK: - BrowserColorSpace

public enum BrowserColorSpace: Sendable {
    case sRGB
    case display(any DisplayProfile)
}

// MARK: - DisplayProfile

public protocol DisplayProfile: AnyObject, Sendable {}
