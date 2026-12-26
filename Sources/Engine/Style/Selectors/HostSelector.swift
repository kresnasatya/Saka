// MARK: - HostSelector
// CSS Shadow 1 §3.2.3: :host is the host of the shadow tree the rule is in, and :host(argument) is
// that host when the argument matches it. In a snapshot the shadow root stands for the host.
struct HostSelector: CSSSelector {
    let argument: (any CSSSelector)?
    var priority: Int { 10 + (argument?.priority ?? 0) }
    var hasSelectors: [HasSelector] { argument?.hasSelectors ?? [] }
    var key: SelectorKey { .host }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        guard let host: Int = snapshot.host(of: index) else { return false }
        return argument.map({ $0.matches(snapshot, host) }) ?? true
    }
}
