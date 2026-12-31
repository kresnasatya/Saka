// MARK: - DocumentOrigin

// HTML §7.1.1: a document from the web has the scheme, host and port of its address as origin.
// Any other has an opaque origin, shared only by the blank frames made inside it.
struct DocumentOrigin {
    let address: WebURL?
    let owner: DocumentID

    static func opaque(owner: DocumentID) -> DocumentOrigin {
        return DocumentOrigin(address: nil, owner: owner)
    }

    // HTML §7.1.1 "serialization of an origin"
    var serialized: String { address?.serializedOrigin ?? "null" }

    func isSameOrigin(as other: DocumentOrigin) -> Bool {
        if site == nil, other.site == nil { return owner == other.owner }
        return site == other.site
    }

    func isOrigin(of url: WebURL) -> Bool {
        return site != nil && site == Self.site(of: url)
    }

    private var site: String? { address.flatMap({ Self.site(of: $0) }) }

    private static func site(of url: WebURL) -> String? {
        return url.scheme == "http" || url.scheme == "https" ? url.origin().lowercased() : nil
    }
}
