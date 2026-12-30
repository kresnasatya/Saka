// MARK: - ClassSelector
struct ClassSelector: CSSSelector {
    let cls: String
    let priority: Int = 10
    var hasSelectors: [HasSelector] { [] }
    var key: SelectorKey { .className(cls) }

    func matches(_ snapshot: StyleSnapshot, _ index: Int) -> Bool {
        return snapshot.node(index).content.attributes["class"]?.classNames.contains(where: { $0 == cls }) == true
    }
}
