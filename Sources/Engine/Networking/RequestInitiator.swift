// MARK: - RequestInitiator

// draft-ietf-httpbis-rfc6265bis-22 §5.2: a page has a "site for cookies", or none when a page of
// another site is around it. §5.8.3 has a rule of its own for a page that opens in the whole tab.
// Saka keeps the site of the address bar for a page without a "site for cookies".
enum RequestInitiator: Hashable, Sendable {
    case user
    case page(Site?)
    case embedded(in: Site)
    case navigation(by: Site?)

    var openingTopPage: RequestInitiator {
        switch self {
        case .user, .navigation: return self
        case .page(let site): return .navigation(by: site)
        case .embedded: return .navigation(by: nil)
        }
    }
}
