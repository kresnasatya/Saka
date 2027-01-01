// MARK: - AccessibilityEntry

struct AccessibilityEntry: Sendable {
    let key: NodeKey
    let label: AccessibilityLabel
    let bounds: Rect

    var role: String { label.role }
    var live: String { label.live }
    var text: String { label.text }
    var announcement: String { label.announcement }
}
