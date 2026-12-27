// MARK: - DOMTree form fields

extension DOMTree {
    // HTML §4.10.19.5: the first legend of a disabled fieldset stays usable.
    func isDisabledField(_ id: NodeID) -> Bool {
        guard let tag: String = tag(of: id), ["button", "input", "select", "textarea"].contains(tag) else { return false }
        if attribute("disabled", of: id) != nil { return true }
        var child: NodeID = id
        while let parent: NodeID = parent(of: child) {
            if self.tag(of: parent) == "fieldset", attribute("disabled", of: parent) != nil,
                children(of: parent).first(where: { self.tag(of: $0) == "legend" }) != child
            {
                return true
            }
            child = parent
        }
        return false
    }
}
