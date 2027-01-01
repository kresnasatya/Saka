// MARK: - StorageMessage

struct StorageMessage: Sendable {
    let change: StorageChange
    let kind: StorageKind
    let scope: StorageScope
    let sender: ObjectIdentifier
}
