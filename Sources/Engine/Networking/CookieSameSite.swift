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

    // draft-ietf-httpbis-rfc6265bis-22 §5.8.3, and §5.6.7.2 "Lax-allowing-unsafe": a new cookie without
    // the attribute also goes along with a form that opens the page.
    func allowsSending(_ status: SameSiteStatus, method: String, isNew: Bool) -> Bool {
        switch (self, status) {
        case (.none, _), (_, .sameSite): return true
        case (.lax, .crossSiteNavigation): return HTTPMethod.isSafe(method)
        case (.unspecified, .crossSiteNavigation): return HTTPMethod.isSafe(method) || isNew
        case (.strict, .crossSiteNavigation), (_, .crossSite): return false
        }
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.7 step 18
    func allowsStoring(_ status: SameSiteStatus) -> Bool {
        return self == .none || status != .crossSite
    }
}
