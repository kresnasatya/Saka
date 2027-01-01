// MARK: - StorageWrite

enum StorageWrite {
    case unchanged
    case refused
    case stored(old: String?)
}
