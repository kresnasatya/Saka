// MARK: - FetchMetadata

enum FetchMetadata {
    private static let destination: String = "Sec-Fetch-Dest"
    private static let mode: String = "Sec-Fetch-Mode"
    private static let site: String = "Sec-Fetch-Site"

    // Fetch Metadata §3 "append the Fetch metadata headers for a request"
    static func set(on headers: inout HTTPHeaders, for modes: RequestModes, to url: WebURL) {
        write(FetchSite(modes, to: url), on: &headers, for: modes, to: url)
    }

    // Fetch Metadata §4.1: every address on the way counts, and the user stays the one who asked.
    // The last header stands for all addresses before this one. Without it there was plain http.
    static func update(on headers: inout HTTPHeaders, for modes: RequestModes, redirectedTo url: WebURL) {
        let now: FetchSite = FetchSite(modes, to: url)
        let last: FetchSite = headers[site].flatMap({ FetchSite(rawValue: $0) }) ?? .crossSite
        write(now == .none ? .none : now.orWorse(last), on: &headers, for: modes, to: url)
    }

    private static func write(_ value: FetchSite, on headers: inout HTTPHeaders, for modes: RequestModes, to url: WebURL) {
        let isTold: Bool = url.isTrustworthy
        headers[destination] = isTold ? modes.destination.rawValue : nil
        headers[mode] = isTold ? modes.access.rawValue : nil
        headers[site] = isTold ? value.rawValue : nil
    }
}

// MARK: - FetchSite

// Fetch Metadata §2.3
private enum FetchSite: String {
    case none
    case sameOrigin = "same-origin"
    case sameSite = "same-site"
    case crossSite = "cross-site"

    init(_ modes: RequestModes, to url: WebURL) {
        if modes.initiator == .user {
            self = .none
        } else if let origin: DocumentOrigin = modes.origin, let page: WebURL = origin.address {
            self = origin.isOrigin(of: url) ? .sameOrigin : Site(page) == Site(url) ? .sameSite : .crossSite
        } else {
            self = .crossSite
        }
    }

    func orWorse(_ other: FetchSite) -> FetchSite {
        if self == .crossSite || other == .crossSite { return .crossSite }
        return self == .sameSite || other == .sameSite ? .sameSite : self
    }
}
