// MARK: - ScopeSelector
// Selectors 4 §8.4: :scope is the element a search starts from, and in a style sheet the root element.
struct ScopeSelector: CSSSelector {
    var priority: Int { 10 }
    var hasSelectors: [HasSelector] { [] }
    var key: SelectorKey { .universal }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        return index == snapshot.root
    }
}
