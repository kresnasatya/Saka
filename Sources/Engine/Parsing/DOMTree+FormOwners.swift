// MARK: - Forms and their fields

extension DOMTree {
    // HTML §4.10.2 "listed"
    static let formFieldTags: Set<String> = ["button", "fieldset", "input", "object", "output", "select", "textarea"]

    // HTML §4.10.18.3: the form that a field names, the one around it, or the one that the parser noted while both are in one tree.
    func form(of field: NodeID) -> NodeID? {
        if isField(field), let name: String = attribute("form", of: field) { return namedForm(name, for: field) }
        var current: NodeID? = field
        while let id: NodeID = current {
            if tag(of: id) == "form" { return id }
            current = parent(of: id)
        }
        guard let form: NodeID = side.embeds.forms.owners[field], contains(form), treeRoot(of: form) == treeRoot(of: field) else { return nil }
        return form
    }

    func fields(of form: NodeID) -> [NodeID] {
        let isSpread: Bool = attribute("id", of: form) != nil || side.embeds.forms.owners.hasFields(of: form)
        return descendants(of: isSpread ? treeRoot(of: form) : form).filter({ isField($0) && self.form(of: $0) == form })
    }

    private func isField(_ id: NodeID) -> Bool {
        return tag(of: id).map({ DOMTree.formFieldTags.contains($0) }) ?? false
    }

    private func namedForm(_ name: String, for field: NodeID) -> NodeID? {
        guard !name.isEmpty, isConnected(field) else { return nil }
        let found: NodeID? = descendants(of: treeRoot(of: field)).first(where: { attribute("id", of: $0) == name })
        return found.flatMap({ tag(of: $0) == "form" ? $0 : nil })
    }

    func noteForms(of copies: [(old: NodeID, new: NodeID)], from source: DOMTree) {
        guard !source.side.embeds.forms.owners.isEmpty else { return }
        let copy: [NodeID: NodeID] = Dictionary(copies.map({ ($0.old, $0.new) }), uniquingKeysWith: { $1 })
        for (old, new): (NodeID, NodeID) in copies {
            if let form: NodeID = source.side.embeds.forms.owners[old].flatMap({ copy[$0] }) { side.embeds.forms.owners[new] = form }
        }
    }

    func descendants(of top: NodeID) -> [NodeID] {
        var found: [NodeID] = []
        var pending: [NodeID] = children(of: top).reversed()
        while let id: NodeID = pending.popLast() {
            found.append(id)
            pending += children(of: id).reversed()
        }
        return found
    }
}
