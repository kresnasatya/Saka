// MARK: - StorageStore

protocol StorageStore: AnyObject {
    func area(_ origin: String) -> StorageArea
    func update<T>(_ origin: String, _ body: (inout StorageArea) -> T) -> T
}
