import Foundation

// MARK: - StylesheetResources

struct StylesheetResources {
    var fetched: [String: FetchedStylesheet] = [:]
    var announced: Set<NodeID> = []
    var edits: StylesheetEdits = StylesheetEdits()
    private var addresses: [NodeID: StylesheetAddress] = [:]

    mutating func address(of link: NodeID, href: String, base: WebURL) -> WebURL {
        if let known: StylesheetAddress = addresses[link], known.href == href { return known.url }
        let url: WebURL = base.resolve(href)
        addresses[link] = StylesheetAddress(href: href, url: url)
        return url
    }

    mutating func forget(_ freed: [NodeID]) {
        announced.subtract(freed)
        edits.forget(freed)
        for id: NodeID in freed { addresses[id] = nil }
    }
}

// MARK: - FetchedStylesheet

struct FetchedStylesheet {
    let text: String
    let address: WebURL
}

// MARK: - StylesheetAddress

private struct StylesheetAddress {
    let href: String
    let url: WebURL
}

// MARK: - StylesheetEdits

// CSSOM §6.1.2: rules that a script changed count instead of the source, until the source itself changes.
struct StylesheetEdits {
    private var texts: [NodeID: (source: String, text: String)] = [:]
    // CSSOM §6.2.3 "adoptedStyleSheets", by the root of the page or a shadow root.
    private(set) var adopted: [NodeID: String] = [:]
    private(set) var pending: Set<NodeID> = []

    mutating func note(_ owner: NodeID) {
        pending.insert(owner)
    }

    mutating func adopt(_ text: String, in tree: NodeID) {
        adopted[tree] = text.isEmpty ? nil : text
    }

    mutating func forget(_ freed: [NodeID]) {
        pending.subtract(freed)
        for id: NodeID in freed {
            adopted[id] = nil
            texts[id] = nil
        }
    }

    mutating func takePending() -> Set<NodeID> {
        defer { pending = [] }
        return pending
    }

    mutating func set(_ text: String, insteadOf source: String, for owner: NodeID) {
        texts[owner] = (source: source, text: text)
    }

    func text(of owner: NodeID, source: String) -> String {
        guard let edit: (source: String, text: String) = texts[owner], edit.source == source else { return source }
        return edit.text
    }
}
