import Foundation

// MARK: - StylesheetResources

struct StylesheetResources {
    var texts: [String: String] = [:]
    var announced: Set<NodeID> = []
    private var addresses: [NodeID: StylesheetAddress] = [:]

    mutating func address(of link: NodeID, href: String, base: WebURL) -> WebURL {
        if let known: StylesheetAddress = addresses[link], known.href == href { return known.url }
        let url: WebURL = base.resolve(href)
        addresses[link] = StylesheetAddress(href: href, url: url)
        return url
    }
}

// MARK: - StylesheetAddress

private struct StylesheetAddress {
    let href: String
    let url: WebURL
}
