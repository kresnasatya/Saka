// MARK: - CookieSameSite

enum CookieSameSite {
    case strict
    case lax
    case none
    case unspecified

    // draft-ietf-httpbis-rfc6265bis-22 §5.6.7: a value that is not known counts as no value.
    init(attribute: String?) {
        switch attribute?.lowercased() {
        case "strict": self = .strict
        case "lax": self = .lax
        case "none": self = .none
        default: self = .unspecified
        }
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.8.3
    func allowsSending(_ status: SameSiteStatus, method: String) -> Bool {
        switch self {
        case .none, .unspecified: return true
        case .lax: return status == .sameSite || (status == .crossSiteNavigation && HTTPMethod.isSafe(method))
        case .strict: return status == .sameSite
        }
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.7 step 18
    func allowsStoring(_ status: SameSiteStatus) -> Bool {
        return self == .none || self == .unspecified || status != .crossSite
    }
}
