import Foundation

struct FieldKeyMap {
    private var layout: [FieldKeySet] = []
    private var style: [FieldKey: FieldKeySet] = [:]

    private static let fieldCount: Int = LayoutField.allCases.count

    private static func slot(_ id: LayoutID, _ field: LayoutField) -> Int {
        return id.index * fieldCount + Int(field.rawValue)
    }

    subscript(key: FieldKey) -> FieldKeySet {
        get {
            switch key.target {
            case .layout(let id, let field):
                let slot: Int = Self.slot(id, field)
                return slot < layout.count ? layout[slot] : []
            case .style:
                return style[key] ?? []
            }
        }
        _modify {
            switch key.target {
            case .layout(let id, let field):
                let slot: Int = Self.slot(id, field)
                if slot >= layout.count {
                    layout.append(contentsOf: repeatElement([], count: slot + 1 - layout.count))
                }
                yield &layout[slot]
            case .style:
                yield &style[key, default: []]
            }
        }
    }

    mutating func remove(_ member: FieldKey, from key: FieldKey) {
        guard !self[key].isEmpty else { return }
        self[key].remove(member)
        if self[key].isEmpty { removeValue(forKey: key) }
    }

    @discardableResult
    mutating func removeValue(forKey key: FieldKey) -> FieldKeySet {
        switch key.target {
        case .layout(let id, let field):
            let slot: Int = Self.slot(id, field)
            guard slot < layout.count else { return [] }
            let value: FieldKeySet = layout[slot]
            layout[slot] = []
            return value
        case .style:
            return style.removeValue(forKey: key) ?? []
        }
    }

    mutating func removeAll(keepingCapacity: Bool) {
        layout.removeAll(keepingCapacity: keepingCapacity)
        style.removeAll(keepingCapacity: keepingCapacity)
    }

    var pairs: [(key: FieldKey, value: FieldKeySet)] {
        var result: [(key: FieldKey, value: FieldKeySet)] = []
        let nodeCount: Int = (layout.count + Self.fieldCount - 1) / Self.fieldCount
        for index in 0..<nodeCount {
            let id: LayoutID = LayoutID(index: index)
            for field in LayoutField.allCases {
                let slot: Int = Self.slot(id, field)
                guard slot < layout.count, !layout[slot].isEmpty else { continue }
                result.append((key: .layout(id, field), value: layout[slot]))
            }
        }
        for (key, value) in style where !value.isEmpty {
            result.append((key: key, value: value))
        }
        return result
    }
}
