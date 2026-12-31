// MARK: - StyleStore

@MainActor
struct StyleStore {
    private var fields: [StyleFields] = []
    private(set) var epoch: UInt64 = 0

    subscript(index: Int) -> StyleFields {
        _read { yield fields[index] }
        _modify {
            let before: UInt64 = fields[index].revision
            defer { epoch &+= fields[index].revision &- before }
            yield &fields[index]
        }
    }

    mutating func append() {
        fields.append(StyleFields())
    }

    mutating func reset(at index: Int) {
        fields[index] = StyleFields()
    }
}
