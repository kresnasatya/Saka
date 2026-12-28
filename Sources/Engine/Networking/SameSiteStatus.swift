// MARK: - SameSiteStatus

// draft-ietf-httpbis-rfc6265bis-22 §5.2, with the page that opens in the whole tab kept apart for §5.7
// step 18 and §5.8.3.
enum SameSiteStatus: String, Codable, Sendable {
    case sameSite
    case crossSiteNavigation
    case crossSite
}

extension RequestInitiator {
    func status(of url: WebURL) -> SameSiteStatus {
        switch self {
        case .user: return .sameSite
        case .page(let site): return site == Site(url) ? .sameSite : .crossSite
        case .embedded: return .crossSite
        case .navigation(let site): return site == Site(url) ? .sameSite : .crossSiteNavigation
        }
    }
}
