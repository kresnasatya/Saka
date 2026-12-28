// MARK: - CacheKey

// Fetch §2.8 "determine the HTTP cache partition": every site in the address bar has its own answers.
// draft-ietf-httpbis-rfc6265bis-22 §5.8.3: the status decides which cookies go along, so an answer
// for one status may not fit another.
struct CacheKey: Hashable, Codable {
    let address: String
    let partition: Site
    let status: SameSiteStatus

    init?(_ url: WebURL, by initiator: RequestInitiator) {
        guard let partition: Site = initiator.cachePartition(for: url) else { return nil }
        self.address = url.origin() + url.path
        self.partition = partition
        self.status = initiator.status(of: url)
    }
}

// MARK: - Partition of a request

extension RequestInitiator {
    func cachePartition(for url: WebURL) -> Site? {
        switch self {
        case .user, .navigation: return Site(url)
        case .page(let site): return site
        case .embedded(let top): return top
        }
    }
}
