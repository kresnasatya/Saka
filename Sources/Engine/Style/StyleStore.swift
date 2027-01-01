// MARK: - StyleStore

struct StyleStore {
    private var fields: [StyleFields] = []
    private var marks: [StyleMarks] = []
    private(set) var epoch: UInt64 = 0
    private var collected: [Int]?
    private(set) var copies: Int = 0

    subscript(style index: Int) -> StyleFields {
        _read { yield fields[index] }
        _modify {
            let before: UInt64 = fields[index].revision
            let address: UnsafePointer<StyleFields>? = collected == nil ? nil : fields.withUnsafeBufferPointer({ $0.baseAddress })
            defer {
                epoch &+= fields[index].revision &- before
                noteCopy(since: address)
            }
            yield &fields[index]
        }
    }

    subscript(marks index: Int) -> StyleMarks {
        _read { yield marks[index] }
        _modify {
            collected?.append(index)
            yield &marks[index]
        }
    }

    var styles: [StyleFields] { fields }

    private mutating func noteCopy(since address: UnsafePointer<StyleFields>?) {
        guard let address, address != fields.withUnsafeBufferPointer({ $0.baseAddress }) else { return }
        copies += 1
    }

    mutating func takeCopies() -> Int {
        defer { copies = 0 }
        return copies
    }

    mutating func append() {
        fields.append(StyleFields())
        marks.append(StyleMarks())
    }

    mutating func reset(at index: Int) {
        fields[index] = StyleFields()
        marks[index] = StyleMarks()
        collected?.append(index)
    }

    // MARK: - Passes

    mutating func takeMarks() -> [StyleMarks] {
        let taken: [StyleMarks] = marks
        marks = Array(repeating: .clean, count: taken.count)
        collected = []
        return taken
    }

    mutating func install(_ result: consuming StyleResult) {
        var result: StyleResult = result
        let address: UnsafePointer<StyleFields>? = fields.withUnsafeBufferPointer({ $0.baseAddress })
        defer { noteCopy(since: address) }
        for (slot, id): (Int, NodeID) in result.styled.ids.enumerated() {
            let before: UInt64 = fields[id.index].revision
            let base: UInt64 = result.styled.bases[slot]
            swap(&fields[id.index], &result.styled.fields[slot])
            if before != base, before != fields[id.index].revision { fields[id.index].raiseRevision(above: before) }
            epoch &+= fields[id.index].revision &- before
        }
        var column: [StyleMarks] = []
        swap(&column, &result.marks)
        if column.count < marks.count { column.append(contentsOf: marks[column.count...]) }
        for index: Int in collected ?? Array(marks.indices) where index < marks.count { column[index].merge(marks[index]) }
        marks = column
        collected = nil
    }

    mutating func apply(_ declarations: [String: String], parent: ComputedStyle?, at index: Int) {
        let before: UInt64 = fields[index].revision
        collected?.append(index)
        fields[index].apply(declarations, parent: parent, marks: &marks[index])
        epoch &+= fields[index].revision &- before
    }

    mutating func set(_ value: AnimatedValue, for property: StyleProperty, at index: Int) {
        let before: UInt64 = fields[index].revision
        let address: UnsafePointer<StyleFields>? = collected == nil ? nil : fields.withUnsafeBufferPointer({ $0.baseAddress })
        collected?.append(index)
        fields[index].set(value, for: property, marks: &marks[index])
        epoch &+= fields[index].revision &- before
        noteCopy(since: address)
    }

    mutating func mutate(at index: Int, _ body: (inout ComputedStyle) -> Void) {
        let before: UInt64 = fields[index].revision
        let address: UnsafePointer<StyleFields>? = collected == nil ? nil : fields.withUnsafeBufferPointer({ $0.baseAddress })
        collected?.append(index)
        fields[index].mutate(body, marks: &marks[index])
        epoch &+= fields[index].revision &- before
        noteCopy(since: address)
    }
}
