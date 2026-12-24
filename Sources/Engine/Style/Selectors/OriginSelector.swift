// MARK: - CascadeOrigin
enum CascadeOrigin {
    case userAgent
    case author
}

// MARK: - OriginSelector
struct OriginSelector: CSSSelector {
    let base: any CSSSelector
    let origin: CascadeOrigin
    let isImportant: Bool
    let layer: CascadeLayer?

    static let normalAuthor: Int = 1

    // CSS Cascade 5 §6.1: of the origins Saka has, in ascending order: normal user agent,
    // normal author, important author, important user agent.
    var precedence: Int {
        switch (origin, isImportant) {
        case (.userAgent, false): return 0
        case (.author, false): return Self.normalAuthor
        case (.author, true): return 2
        case (.userAgent, true): return 3
        }
    }
    var priority: Int { base.priority }
    var hasSelectors: [HasSelector] { base.hasSelectors }
    var key: SelectorKey { base.key }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        return base.matches(snapshot, index)
    }
}
