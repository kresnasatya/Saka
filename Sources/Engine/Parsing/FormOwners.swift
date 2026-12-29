// MARK: - FormOwners

// HTML §4.10.18.3 "form owner": what the parser noted for the fields that have no form around them.
struct FormOwners {
    private var owners: [NodeID: NodeID] = [:]

    var isEmpty: Bool { owners.isEmpty }

    subscript(field: NodeID) -> NodeID? {
        get { owners[field] }
        set { owners[field] = newValue }
    }

    func hasFields(of form: NodeID) -> Bool {
        return owners.values.contains(form)
    }

    mutating func forget(_ freed: [NodeID]) {
        guard !isEmpty else { return }
        let gone: Set<NodeID> = Set(freed)
        owners = owners.filter({ !gone.contains($0.key) && !gone.contains($0.value) })
    }
}
