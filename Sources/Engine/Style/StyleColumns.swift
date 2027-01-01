// MARK: - StyleColumns

final class StyleColumns {
    private let dom: DOMTree

    init(dom: DOMTree) {
        self.dom = dom
    }

    func computed(_ index: Int) -> ComputedStyle { dom[style: NodeID(index: index)].computed }
    func shared(_ index: Int) -> SharedStyle { dom[style: NodeID(index: index)].shared }
    func resolved(_ index: Int) -> ResolvedStyle { dom[style: NodeID(index: index)].resolved }
    func customProperties(_ index: Int) -> CustomProperties { dom[style: NodeID(index: index)].customProperties }
    func revision(_ index: Int) -> UInt64 { dom[style: NodeID(index: index)].revision }
    func dependencies(_ index: Int) -> StyleDependencies { dom[style: NodeID(index: index)].dependencies }

    func setCustomProperties(_ custom: CustomProperties, at index: Int) {
        dom[style: NodeID(index: index)].customProperties = custom
    }

    func noteParentDependency(at index: Int) {
        dom[style: NodeID(index: index)].noteParentDependency()
    }

    func adopt(_ new: ResolvedStyle, at index: Int) {
        dom.adopt(new, for: NodeID(index: index))
    }

    func reapplyInherited(at index: Int, parent: ComputedStyle?, in around: StyleSurroundings) -> Bool? {
        return dom.reapplyInherited(of: NodeID(index: index), parent: parent, in: around)
    }

    func isDirty(_ index: Int) -> Bool { dom[marks: NodeID(index: index)].isDirty }
    func hasDirtyDescendant(_ index: Int) -> Bool { dom[marks: NodeID(index: index)].hasDirtyDescendant }

    func markAll(_ index: Int) {
        dom[marks: NodeID(index: index)].markAll()
    }

    func markDirtyDescendants(_ index: Int) {
        dom[marks: NodeID(index: index)].markDirtyDescendants()
    }

    func clearDirtyDescendants(_ index: Int) {
        dom[marks: NodeID(index: index)].clearDirtyDescendants()
    }
}
