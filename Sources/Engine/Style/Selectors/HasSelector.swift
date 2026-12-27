import Foundation

// MARK: - HasSelector
struct HasSelector: CSSSelector {
    private static let counterLock: NSLock = NSLock()
    nonisolated(unsafe) private static var counter: Int = 0
    let id: Int
    let inner: any CSSSelector
    let combinator: Combinator
    var priority: Int { inner.priority }
    var hasSelectors: [HasSelector] { [self] }
    var key: SelectorKey { .universal }

    // Selectors 4 §3.4: a relative selector may start with a combinator; without one it means a descendant.
    init(inner: any CSSSelector, combinator: Combinator) {
        self.id = HasSelector.counterLock.withLock({
            defer { HasSelector.counter += 1 }
            return HasSelector.counter
        })
        self.inner = inner
        self.combinator = combinator
    }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        return snapshot.node(index).state.satisfiedHas.contains(id)
    }
}
