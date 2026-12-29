// MARK: - Forms and their fields

extension DOMTree {
    // HTML §4.10.2 "listed"
    static let formFieldTags: Set<String> = ["button", "fieldset", "input", "object", "output", "select", "textarea"]

    // HTML §4.10.18.3: the form around a field, or the one that the parser noted while both are in one tree.
    func form(of field: NodeID) -> NodeID? {
        var current: NodeID? = field
        while let id: NodeID = current {
            if tag(of: id) == "form" { return id }
            current = parent(of: id)
        }
        guard let form: NodeID = side.embeds.forms[field], contains(form), treeRoot(of: form) == treeRoot(of: field) else { return nil }
        return form
    }

    func fields(of form: NodeID) -> [NodeID] {
        let isSpread: Bool = side.embeds.forms.hasFields(of: form)
        return descendants(of: isSpread ? treeRoot(of: form) : form).filter({ (id: NodeID) -> Bool in
            return tag(of: id).map({ DOMTree.formFieldTags.contains($0) }) ?? false && self.form(of: id) == form
        })
    }

    func noteForms(of copies: [(old: NodeID, new: NodeID)], from source: DOMTree) {
        guard !source.side.embeds.forms.isEmpty else { return }
        let copy: [NodeID: NodeID] = Dictionary(copies.map({ ($0.old, $0.new) }), uniquingKeysWith: { $1 })
        for (old, new): (NodeID, NodeID) in copies {
            if let form: NodeID = source.side.embeds.forms[old].flatMap({ copy[$0] }) { side.embeds.forms[new] = form }
        }
    }

    private func descendants(of top: NodeID) -> [NodeID] {
        var found: [NodeID] = []
        var pending: [NodeID] = children(of: top).reversed()
        while let id: NodeID = pending.popLast() {
            found.append(id)
            pending += children(of: id).reversed()
        }
        return found
    }
}
