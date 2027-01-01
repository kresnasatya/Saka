// MARK: - StorageArea

struct StorageArea {
    static let limit: Int = 5 * 1024 * 1024

    private var keys: [String] = []
    private var values: [String: String] = [:]
    private var size: Int = 0

    init() {}

    init(_ items: [StorageItem]) {
        for item in items {
            _ = set(item.value, for: item.key)
        }
    }

    var count: Int { keys.count }

    var items: [StorageItem] {
        return keys.map({ StorageItem(key: $0, value: values[$0] ?? "") })
    }

    subscript(key: String) -> String? { values[key] }

    func key(at index: Int) -> String? {
        return keys.indices.contains(index) ? keys[index] : nil
    }

    mutating func set(_ value: String, for key: String) -> Bool {
        let old: String? = values[key]
        let freed: Int = old.map({ $0.utf8.count + key.utf8.count }) ?? 0
        let newSize: Int = size - freed + key.utf8.count + value.utf8.count
        guard newSize <= Self.limit else { return false }
        if old == nil { keys.append(key) }
        values[key] = value
        size = newSize
        return true
    }

    mutating func write(_ value: String, for key: String) -> StorageWrite {
        let old: String? = values[key]
        if old == value { return .unchanged }
        return set(value, for: key) ? .stored(old: old) : .refused
    }

    mutating func remove(_ key: String) -> String? {
        guard let old: String = values.removeValue(forKey: key) else { return nil }
        keys.removeAll(where: { $0 == key })
        size -= key.utf8.count + old.utf8.count
        return old
    }

    mutating func removeAll() {
        self = StorageArea()
    }
}

// MARK: - StorageItem

struct StorageItem: Codable {
    let key: String
    let value: String
}
