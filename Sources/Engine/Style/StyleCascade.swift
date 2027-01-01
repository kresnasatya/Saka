import Foundation

// MARK: - StyleScope

struct StyleScope {
    let direct: Set<NodeID>

    var isEmpty: Bool { direct.isEmpty }

    func matches(_ id: NodeID) -> Bool {
        direct.contains(id)
    }
}

// MARK: - StyleCascade

final class StyleCascade {
    let rules: TreeRules
    let media: MediaFeatures
    let scope: StyleScope?
    let table: StyleTable

    init(
        rules: TreeRules,
        media: MediaFeatures,
        scope: StyleScope?,
        table: StyleTable = StyleTable()
    ) {
        self.rules = rules
        self.media = media
        self.scope = scope
        self.table = table
    }
}
