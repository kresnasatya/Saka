// MARK: - StyleTable

@MainActor
final class StyleTable {
    static let shared: StyleTable = StyleTable()
    private static let smallestLimit: Int = 256

    private var stylesByHash: [Int: [SharedStyle]] = [:]
    private(set) var count: Int = 0
    private var limit: Int = StyleTable.smallestLimit

    func share(_ style: ComputedStyle) -> SharedStyle {
        let hash: Int = style.hashValue
        if let known: SharedStyle = stylesByHash[hash]?.first(where: { $0.value == style }) { return known }
        if count >= limit { dropUnused() }
        let added: SharedStyle = SharedStyle(style)
        stylesByHash[hash, default: []].append(added)
        count += 1
        return added
    }

    private func dropUnused() {
        let before: Int = count
        count = 0
        for hash in Array(stylesByHash.keys) {
            guard var styles: [SharedStyle] = stylesByHash.removeValue(forKey: hash) else { continue }
            for index in styles.indices.reversed() where isKnownUniquelyReferenced(&styles[index]) {
                styles.remove(at: index)
            }
            guard !styles.isEmpty else { continue }
            count += styles.count
            stylesByHash[hash] = styles
        }
        limit = max(Self.smallestLimit, count * 2)
        profiler.count("style.table.dropped", by: before - count)
    }
}
