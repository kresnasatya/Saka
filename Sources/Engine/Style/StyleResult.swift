// MARK: - StyleResult

struct StyleResult {
    var styled: StyledNodes
    var applied: AppliedStyles
    var marks: [StyleMarks]

    static var empty: StyleResult {
        return StyleResult(styled: StyledNodes(nodeCount: 0), applied: AppliedStyles(), marks: [])
    }

    var epochChange: UInt64 {
        var change: UInt64 = 0
        for slot: Int in styled.fields.indices {
            change &+= styled.fields[slot].revision &- styled.bases[slot]
        }
        return change
    }

    func computed(at index: Int) -> ComputedStyle {
        return styled.fields[slot(of: index)].computed
    }

    func unknownValue(_ key: String, at index: Int) -> String? {
        return styled.fields[slot(of: index)].unknownValue(key)
    }

    private func slot(of index: Int) -> Int {
        guard let slot: Int = styled.slot(of: index) else {
            preconditionFailure("a style pass made no style for an applied node")
        }
        return slot
    }

    mutating func set(_ value: AnimatedValue, for property: StyleProperty, at index: Int) {
        let slot: Int = slot(of: index)
        styled.fields[slot].set(value, for: property, marks: &marks[index])
    }
}
