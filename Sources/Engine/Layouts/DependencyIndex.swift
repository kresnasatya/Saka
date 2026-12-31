import Foundation

struct DependencyIndex {
    private var storage: DependencyStorage = DependencyStorage()

    private var dependents: FieldKeyMap {
        _read { yield storage.dependents }
        _modify {
            makeUnique()
            yield &storage.dependents
        }
    }

    private var inputsByDependent: FieldKeyMap {
        _read { yield storage.inputsByDependent }
        _modify {
            makeUnique()
            yield &storage.inputsByDependent
        }
    }

    mutating func hasNoOtherOwner() -> Bool {
        return isKnownUniquelyReferenced(&storage)
    }

    private mutating func makeUnique() {
        guard !isKnownUniquelyReferenced(&storage) else { return }
        profiler.count("layout.dependencies.copy")
        storage = storage.copy()
    }

    mutating func rebuild(from tree: LayoutTree) {
        dependents.removeAll(keepingCapacity: true)
        inputsByDependent.removeAll(keepingCapacity: true)
        for id in tree.liveIDs {
            for field in LayoutField.allCases where tree.isUsed(field, at: id) {
                let dependent: FieldKey = .layout(id, field)
                for input in LayoutInputTable.inputs(for: id, field: field, in: tree) {
                    add(dependent, for: input)
                }
            }
        }
    }

    func fields(for key: FieldKey) -> FieldKeySet {
        return dependents[key]
    }

    mutating func add(_ dependent: FieldKey, for key: FieldKey) {
        dependents[key].insert(dependent)
        inputsByDependent[dependent].insert(key)
    }

    mutating func removeDependent(
        _ dependent: FieldKey,
        skippingRemoved removed: Set<LayoutID>? = nil
    ) {
        for key in inputsByDependent.removeValue(forKey: dependent) {
            if let removed, case .layout(let owner, _) = key.target, removed.contains(owner) {
                continue
            }
            dependents.remove(dependent, from: key)
        }
    }

    mutating func removeEdge(_ dependent: FieldKey, for input: FieldKey) {
        inputsByDependent.remove(input, from: dependent)
        dependents.remove(dependent, from: input)
    }

    mutating func replaceDependent(_ dependent: FieldKey, with inputs: [FieldKey]) {
        let next: FieldKeySet = FieldKeySet(inputs)
        let current: FieldKeySet = inputsByDependent[dependent]
        if current == next {
            profiler.count("layout.dependencies.replaceSkipped")
            return
        }
        for input in current where !next.contains(input) {
            dependents.remove(dependent, from: input)
        }
        for input in next where !current.contains(input) {
            dependents[input].insert(dependent)
        }
        inputsByDependent[dependent] = next
    }

    mutating func reindex(_ id: LayoutID, inputs: [LayoutField: [FieldKey]]) {
        reindex(id, fields: LayoutField.allCases, inputs: inputs)
    }

    mutating func replaceInput(
        _ dependent: FieldKey,
        old: FieldKey,
        new: FieldKey
    ) {
        guard old != new,
            inputsByDependent[dependent].contains(old)
        else { return }
        inputsByDependent[dependent].remove(old)
        inputsByDependent[dependent].insert(new)

        dependents.remove(dependent, from: old)
        dependents[new].insert(dependent)
    }

    mutating func reindex(
        _ id: LayoutID,
        fields: [LayoutField],
        inputs: [LayoutField: [FieldKey]]
    ) {
        for field in fields {
            replaceDependent(.layout(id, field), with: inputs[field] ?? [])
        }
    }

    mutating func removeInputKey(_ key: FieldKey) {
        guard !dependents[key].isEmpty else { return }
        for dependent in dependents.removeValue(forKey: key) {
            inputsByDependent.remove(key, from: dependent)
        }
    }

    mutating func removeLayoutEdges(for id: LayoutID) {
        for field in LayoutField.allCases {
            let key: FieldKey = .layout(id, field)
            removeDependent(key)
            dependents.removeValue(forKey: key)
        }
    }

    mutating func removeLayoutEdges(for ids: Set<LayoutID>) {
        guard !ids.isEmpty else { return }
        profiler.measure("layout.sweep.edges.dependents", {
            for id in ids {
                for field in LayoutField.allCases {
                    removeDependent(.layout(id, field), skippingRemoved: ids)
                }
            }
        })
        profiler.measure("layout.sweep.edges.keys", {
            for id in ids {
                for field in LayoutField.allCases {
                    dependents.removeValue(forKey: .layout(id, field))
                }
            }
        })
    }

    var namedBoxes: Set<LayoutID> {
        var boxes: Set<LayoutID> = []
        for (key, others) in dependents.pairs + inputsByDependent.pairs {
            for named: FieldKey in [key] + others {
                if case .layout(let id, _) = named.target { boxes.insert(id) }
            }
        }
        return boxes
    }

    func count(of key: FieldKey) -> Int {
        return dependents[key].count
    }

    func fieldKeys(for dependent: FieldKey) -> Set<FieldKey> {
        var keys: Set<FieldKey> = []
        for (input, list) in dependents.pairs where list.contains(dependent) {
            keys.insert(input)
        }
        return keys
    }
}

// MARK: - DependencyStorage

private final class DependencyStorage {
    var dependents: FieldKeyMap
    var inputsByDependent: FieldKeyMap

    init(
        dependents: FieldKeyMap = FieldKeyMap(),
        inputsByDependent: FieldKeyMap = FieldKeyMap()
    ) {
        self.dependents = dependents
        self.inputsByDependent = inputsByDependent
    }

    func copy() -> DependencyStorage {
        return DependencyStorage(dependents: dependents, inputsByDependent: inputsByDependent)
    }
}
