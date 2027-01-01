// MARK: - PageLayout

struct PageLayout {
    var tree: LayoutTree
    private var recordedEdits: [LayoutEdit]?

    init(_ tree: LayoutTree) {
        self.tree = tree
        self.recordedEdits = nil
    }

    mutating func change(_ body: (inout LayoutTree) -> Void) {
        body(&tree)
    }

    mutating func takeTree() -> LayoutTree {
        var taken: LayoutTree = LayoutTree.vacant
        swap(&taken, &tree)
        return taken
    }

    mutating func install(_ finished: LayoutTree) -> LayoutTree {
        let retired: LayoutTree = tree
        tree = finished
        return retired
    }

    // MARK: - Edits during a background pass

    mutating func startRecordingEdits() {
        recordedEdits = []
    }

    mutating func record(_ edit: LayoutEdit) {
        recordedEdits?.append(edit)
    }

    mutating func takeRecordedEdits() -> [LayoutEdit] {
        let edits: [LayoutEdit] = recordedEdits ?? []
        recordedEdits = nil
        return edits
    }
}
