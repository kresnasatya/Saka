// MARK: - FormTable

struct FormTable {
    var owners: FormOwners = FormOwners()
    var changes: [NodeID: ValueChange] = [:]
    var messages: [NodeID: String] = [:]

    mutating func forget(_ freed: [NodeID]) {
        owners.forget(freed)
        for id: NodeID in freed {
            changes[id] = nil
            messages[id] = nil
        }
    }
}

// MARK: - ValueChange

// HTML §4.10.18.1: whether a field still has the value of the page, and who changed it last.
struct ValueChange {
    let defaultValue: String?
    let isByUser: Bool
}
