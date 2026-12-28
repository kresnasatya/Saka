// MARK: - Site

// HTML §7.1.1 "obtain a site" and "same site"
struct Site: Hashable, Codable, Sendable {
    let scheme: String
    let domain: String

    init(_ url: WebURL) {
        self.scheme = url.scheme
        self.domain = Self.domain(of: url.host)
    }

    static func domain(of host: String) -> String {
        return PublicSuffixList.registrableDomain(of: host) ?? host.lowercased()
    }
}
