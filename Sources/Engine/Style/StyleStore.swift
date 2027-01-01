// MARK: - StyleStore

struct StyleStore {
    private var fields: [StyleFields] = []
    private var marks: [StyleMarks] = []
    private(set) var epoch: UInt64 = 0

    subscript(style index: Int) -> StyleFields {
        _read { yield fields[index] }
        _modify {
            let before: UInt64 = fields[index].revision
            defer { epoch &+= fields[index].revision &- before }
            yield &fields[index]
        }
    }

    subscript(marks index: Int) -> StyleMarks {
        _read { yield marks[index] }
        _modify { yield &marks[index] }
    }

    mutating func append() {
        fields.append(StyleFields())
        marks.append(StyleMarks())
    }

    mutating func reset(at index: Int) {
        fields[index] = StyleFields()
        marks[index] = StyleMarks()
    }

    mutating func adopt(_ new: ResolvedStyle, at index: Int) {
        let before: UInt64 = fields[index].revision
        fields[index].adopt(new, marks: &marks[index])
        epoch &+= fields[index].revision &- before
    }

    mutating func apply(_ declarations: [String: String], parent: ComputedStyle?, at index: Int) {
        let before: UInt64 = fields[index].revision
        fields[index].apply(declarations, parent: parent, marks: &marks[index])
        epoch &+= fields[index].revision &- before
    }

    mutating func set(_ value: AnimatedValue, for property: StyleProperty, at index: Int) {
        let before: UInt64 = fields[index].revision
        fields[index].set(value, for: property, marks: &marks[index])
        epoch &+= fields[index].revision &- before
    }

    mutating func mutate(at index: Int, _ body: (inout ComputedStyle) -> Void) {
        let before: UInt64 = fields[index].revision
        fields[index].mutate(body, marks: &marks[index])
        epoch &+= fields[index].revision &- before
    }

    mutating func reapplyInherited(at index: Int, parent: ComputedStyle?, in around: StyleSurroundings) -> Bool? {
        let before: UInt64 = fields[index].revision
        defer { epoch &+= fields[index].revision &- before }
        return fields[index].reapplyInherited(parent: parent, in: around, marks: &marks[index])
    }
}
