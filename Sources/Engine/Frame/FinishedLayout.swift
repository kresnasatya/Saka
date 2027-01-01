// MARK: - FinishedLayout

struct FinishedLayout {
    let tree: LayoutTreeHandoff
    let effects: [LayoutEffect]
    let removed: Set<LayoutID>
}
