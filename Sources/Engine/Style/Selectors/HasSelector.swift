import Foundation

// MARK: - HasSelector
struct HasSelector: CSSSelector {
    private static let counterLock: NSLock = NSLock()
    nonisolated(unsafe) private static var counter: Int = 0
    let id: Int
    let inner: any CSSSelector
    var priority: Int { inner.priority }
    var hasSelectors: [HasSelector] { [self] }
    var key: SelectorKey { .universal }

    init(inner: any CSSSelector) {
        self.id = HasSelector.counterLock.withLock({
            defer { HasSelector.counter += 1 }
            return HasSelector.counter
        })
        self.inner = inner
    }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        return snapshot.node(index).state.satisfiedHas.contains(id)
    }
}
