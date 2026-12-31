// MARK: - StyleCache

@MainActor
final class StyleCache {
    nonisolated static let defaultLimit: Int = 4096

    private let limit: Int
    private var document: DocumentMetrics = .initial
    private var entries: [StyleCacheKey: Entry] = [:]
    var count: Int { return entries.count }

    private struct Entry {
        let parent: SharedStyle
        let style: ResolvedStyle
    }

    nonisolated init(limit: Int = StyleCache.defaultLimit) {
        self.limit = limit
    }

    func style(for key: StyleCacheKey, in document: DocumentMetrics) -> ResolvedStyle? {
        guard self.document == document else { return nil }
        return entries[key]?.style
    }

    func store(_ style: ResolvedStyle, for key: StyleCacheKey, parent: SharedStyle, in document: DocumentMetrics) {
        guard limit > 0 else { return }
        if self.document != document || entries.count >= limit { entries.removeAll(keepingCapacity: true) }
        self.document = document
        entries[key] = Entry(parent: parent, style: style)
    }
}

// MARK: - StyleCacheKey

struct StyleCacheKey: Hashable {
    let rules: [Int]
    let parent: ObjectIdentifier
    let isElement: Bool
}
