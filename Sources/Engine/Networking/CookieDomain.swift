// MARK: - CookieDomain

struct CookieDomain: Equatable {
    let text: String
    let isHostOnly: Bool

    // RFC 6265 §5.3 steps 4 to 6, with §5.2.3: a "." in front does not count. A cookie for a public
    // suffix or for a domain the host is not in is refused.
    init?(attribute: String?, from url: WebURL) {
        let host: String = url.host.lowercased()
        let given: String = attribute?.lowercased() ?? ""
        let domain: String = given.hasPrefix(".") ? String(given.dropFirst()) : given
        let isOwned: Bool = PublicSuffixList.registrableDomain(of: domain) != nil
        if domain.isEmpty || (domain == host && !isOwned) {
            self.text = host
            self.isHostOnly = true
        } else if isOwned, Self.matches(host, domain) {
            self.text = domain
            self.isHostOnly = false
        } else {
            return nil
        }
    }

    func covers(_ url: WebURL) -> Bool {
        let host: String = url.host.lowercased()
        return isHostOnly ? host == text : Self.matches(host, text)
    }

    func overlaps(_ other: CookieDomain) -> Bool {
        return Self.matches(text, other.text) || Self.matches(other.text, text)
    }

    // RFC 6265 §5.1.3
    private static func matches(_ name: String, _ domain: String) -> Bool {
        return name == domain || (name.hasSuffix("." + domain) && !IPAddress.isHostLiteral(name))
    }
}
