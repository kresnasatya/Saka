// MARK: - StyleColumns

struct StyleColumns {
    private let old: [StyleFields]
    private(set) var styled: StyledNodes
    private(set) var marks: [StyleMarks]

    init(styles: [StyleFields], marks: [StyleMarks]) {
        self.old = styles
        self.styled = StyledNodes(nodeCount: styles.count)
        self.marks = marks
    }

    init(result: consuming StyleResult, styles: [StyleFields]) {
        self.old = styles
        self.styled = result.styled
        self.marks = result.marks
    }

    consuming func result(applied: AppliedStyles = AppliedStyles()) -> StyleResult {
        return StyleResult(styled: styled, applied: applied, marks: marks)
    }

    // MARK: - Reads

    func computed(_ index: Int) -> ComputedStyle {
        guard let slot: Int = styled.slot(of: index) else { return old[index].computed }
        return styled.fields[slot].computed
    }

    func shared(_ index: Int) -> SharedStyle {
        guard let slot: Int = styled.slot(of: index) else { return old[index].shared }
        return styled.fields[slot].shared
    }

    func childRule(_ index: Int) -> LayoutStyle.ChildRule {
        return shared(index).value.layout.childRule
    }

    func text(_ index: Int) -> TextStyle {
        return shared(index).value.text
    }

    func resolved(_ index: Int) -> ResolvedStyle {
        guard let slot: Int = styled.slot(of: index) else { return old[index].resolved }
        return styled.fields[slot].resolved
    }

    func customProperties(_ index: Int) -> CustomProperties {
        guard let slot: Int = styled.slot(of: index) else { return old[index].customProperties }
        return styled.fields[slot].customProperties
    }

    func revision(_ index: Int) -> UInt64 {
        guard let slot: Int = styled.slot(of: index) else { return old[index].revision }
        return styled.fields[slot].revision
    }

    func usesForcedColors(_ index: Int) -> Bool {
        guard let slot: Int = styled.slot(of: index) else { return old[index].unknownValue(forcedColorsAppliedKey) == "active" }
        return styled.fields[slot].unknownValue(forcedColorsAppliedKey) == "active"
    }

    func dependencies(_ index: Int) -> StyleDependencies {
        guard let slot: Int = styled.slot(of: index) else { return old[index].dependencies }
        return styled.fields[slot].dependencies
    }

    func isDirty(_ index: Int) -> Bool { marks[index].isDirty }
    func hasDirtyDescendant(_ index: Int) -> Bool { marks[index].hasDirtyDescendant }

    // MARK: - Writes

    private mutating func slot(for index: Int) -> Int {
        if let slot: Int = styled.slot(of: index) { return slot }
        return styled.append(index, old[index], base: old[index].revision)
    }

    mutating func setCustomProperties(_ custom: CustomProperties, at index: Int) {
        let slot: Int = slot(for: index)
        styled.fields[slot].customProperties = custom
    }

    mutating func noteParentDependency(at index: Int) {
        let slot: Int = slot(for: index)
        styled.fields[slot].noteParentDependency()
    }

    mutating func adopt(_ new: ResolvedStyle, custom: CustomProperties, at index: Int) {
        guard let slot: Int = styled.slot(of: index) else {
            let fields: StyleFields = StyleFields(adopting: new, custom: custom, over: old[index], marks: &marks[index])
            _ = styled.append(index, fields, base: old[index].revision)
            return
        }
        styled.fields[slot].customProperties = custom
        styled.fields[slot].adopt(new, marks: &marks[index])
    }

    mutating func reapplyInherited(at index: Int, parent: ComputedStyle?, in around: StyleSurroundings) -> Bool? {
        let slot: Int = slot(for: index)
        return styled.fields[slot].reapplyInherited(parent: parent, in: around, marks: &marks[index])
    }

    mutating func takeLayoutChanges(_ index: Int) -> StylePropertySet {
        return marks[index].takeLayoutChanges()
    }

    mutating func markAll(_ index: Int) {
        marks[index].markAll()
    }

    mutating func markDirtyDescendants(_ index: Int) {
        marks[index].markDirtyDescendants()
    }

    mutating func clearDirtyDescendants(_ index: Int) {
        marks[index].clearDirtyDescendants()
    }
}
