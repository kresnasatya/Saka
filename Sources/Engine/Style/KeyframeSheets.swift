// MARK: - KeyframeSheets

struct KeyframeSheets {
    var document: [String: [Keyframe]] = [:]
    var shadows: [NodeID: [String: [Keyframe]]] = [:]

    var isEmpty: Bool { document.isEmpty && shadows.isEmpty }

    // CSS Animations 1 §4.2: a name is looked up in the tree of the element, then in the trees around it.
    func frames(named name: String, for index: Int, in snapshot: StyleSnapshot) -> [Keyframe]? {
        var tree: NodeID? = snapshot.shadowRoot(of: index) ?? snapshot.shadowRoot(around: index)
        while let root: NodeID = tree {
            if let found: [Keyframe] = shadows[root]?[name] { return found }
            tree = snapshot.nodes[root.index]?.identity.border.flatMap({ snapshot.shadowRoot(around: $0.index) })
        }
        return document[name]
    }
}

// MARK: - KeyframeContext

struct KeyframeContext {
    let sheets: KeyframeSheets
    let running: AnimationTable
}
