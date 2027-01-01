// MARK: - StorageStore

protocol StorageStore: AnyObject {
    func read<T>(_ origin: String, _ body: (StorageArea) -> T) -> T
    func update<T>(_ origin: String, _ body: (inout StorageArea) -> T) -> T
}

extension StorageStore {
    func area(_ origin: String) -> StorageArea {
        return read(origin, { (area: StorageArea) -> StorageArea in area })
    }
}
