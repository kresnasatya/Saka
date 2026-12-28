// MARK: - Template contents

// HTML §4.12.3: the nodes inside a template are no children of it. They are in a fragment of their own, which
// belongs to a document that is never shown.
extension DOMTree {
    func templateContents(of id: NodeID) -> NodeID? {
        return element(id)?.slots.templateContents
    }

    func holder(of id: NodeID) -> NodeID {
        return templateContents(of: id) ?? id
    }

    func scripts(in id: NodeID) -> [NodeID] {
        var found: [NodeID] = []
        var pending: [NodeID] = [id]
        while let node: NodeID = pending.popLast() {
            if tag(of: node) == "script" { found.append(node) }
            pending += children(of: holder(of: node)).reversed()
        }
        return found
    }
}
