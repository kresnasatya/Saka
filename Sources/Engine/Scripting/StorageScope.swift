// MARK: - StorageScope

// HTML §12.2.1: local storage is shared by origin, session storage only inside one tab.
struct StorageScope: Sendable {
    let origin: String
    let tab: ObjectIdentifier?

    func isShared(_ kind: StorageKind, with other: StorageScope) -> Bool {
        return origin == other.origin && (kind == .local || tab == other.tab)
    }
}
