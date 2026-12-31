import Foundation

// MARK: - FieldKeySet

struct FieldKeySet: Equatable {
    private var keys: [FieldKey] = []

    var isEmpty: Bool { return keys.isEmpty }
    var count: Int { return keys.count }

    init() {}

    init(_ members: some Sequence<FieldKey>) {
        for key: FieldKey in members.sorted(by: { $0.raw < $1.raw }) where keys.last != key { keys.append(key) }
    }

    func contains(_ key: FieldKey) -> Bool {
        let index: Int = place(of: key)
        return index < keys.count && keys[index] == key
    }

    mutating func insert(_ key: FieldKey) {
        guard let last: FieldKey = keys.last, last.raw >= key.raw else { return keys.append(key) }
        let index: Int = place(of: key)
        if keys[index] != key { keys.insert(key, at: index) }
    }

    mutating func remove(_ key: FieldKey) {
        let index: Int = place(of: key)
        if index < keys.count, keys[index] == key { keys.remove(at: index) }
    }

    private func place(of key: FieldKey) -> Int {
        var low: Int = 0
        var high: Int = keys.count
        while low < high {
            let middle: Int = (low + high) / 2
            if keys[middle].raw < key.raw { low = middle + 1 } else { high = middle }
        }
        return low
    }
}

// MARK: - Sequence

extension FieldKeySet: Sequence, ExpressibleByArrayLiteral {
    init(arrayLiteral members: FieldKey...) {
        self.init(members)
    }

    func makeIterator() -> IndexingIterator<[FieldKey]> {
        return keys.makeIterator()
    }
}
