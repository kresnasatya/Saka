// MARK: - StyleMarks

struct StyleMarks: Equatable {
    static let clean: StyleMarks = StyleMarks(needsRestyle: false)

    var dirtyKeys: StylePropertySet = []
    var needsRestyle: Bool = true
    var descendantsDirty: Bool = false
    var layoutChanges: StylePropertySet = []

    var isDirty: Bool {
        if needsRestyle { return true }
        return !dirtyKeys.isEmpty
    }

    var hasDirtyDescendant: Bool {
        return descendantsDirty
    }

    var hasLayoutChanges: Bool {
        return !layoutChanges.subtracting(StyleProperty.paintOnly).isEmpty
    }

    mutating func takeLayoutChanges() -> StylePropertySet {
        guard !layoutChanges.isEmpty else { return [] }
        let taken: StylePropertySet = layoutChanges
        layoutChanges = []
        return taken
    }

    mutating func markAll() {
        needsRestyle = true
        dirtyKeys = StyleProperty.all
    }

    mutating func markDirtyDescendants() {
        descendantsDirty = true
    }

    mutating func clearDirtyDescendants() {
        descendantsDirty = false
    }

    mutating func merge(_ other: StyleMarks) {
        dirtyKeys.formUnion(other.dirtyKeys)
        needsRestyle = needsRestyle || other.needsRestyle
        descendantsDirty = descendantsDirty || other.descendantsDirty
        layoutChanges.formUnion(other.layoutChanges)
    }
}
