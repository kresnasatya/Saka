// MARK: - RequestInitiator

// draft-ietf-httpbis-rfc6265bis-22 §5.2: a page has a "site for cookies", or none when a page of
// another site is around it. §5.8.3 has a rule of its own for a page that opens in the whole tab.
enum RequestInitiator: Hashable, Sendable {
    case user
    case page(Site?)
    case navigation(by: Site?)

    var openingTopPage: RequestInitiator {
        guard case .page(let site) = self else { return self }
        return .navigation(by: site)
    }
}
