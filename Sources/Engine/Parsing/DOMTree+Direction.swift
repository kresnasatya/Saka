// MARK: - Direction of elements

extension DOMTree {
    // HTML §3.2.6.4 "auto-directionality form-associated elements"
    func directionIsOfValue(_ id: NodeID) -> Bool {
        if isTextArea(id) { return true }
        guard tag(of: id) == "input" else { return false }
        let type: String = attribute("type", of: id)?.lowercased() ?? "text"
        return ["hidden", "submit", "reset", "button"].contains(type) || !Self.typesWithoutText.union(Self.typesWithNumbers).contains(type)
    }

    // HTML §3.2.6.4 "directionality"
    func direction(of element: NodeID) -> TextDirection {
        var current: NodeID? = element
        while let id: NodeID = current {
            switch declaredDirection(of: id) {
            case "ltr": return .ltr
            case "rtl": return .rtl
            case "auto": return autoDirection(of: id) ?? .ltr
            default: break
            }
            if tag(of: id) == "input", attribute("type", of: id)?.lowercased() == "tel" { return .ltr }
            current = parent(of: id).flatMap({ fragment($0)?.host ?? $0 })
        }
        return .ltr
    }

    private func declaredDirection(of id: NodeID) -> String? {
        let declared: String? = attribute("dir", of: id)?.lowercased()
        if let declared: String, ["ltr", "rtl", "auto"].contains(declared) { return declared }
        return tag(of: id) == "bdi" ? "auto" : nil
    }

    private func autoDirection(of id: NodeID) -> TextDirection? {
        if directionIsOfValue(id) {
            let value: String = fieldText(of: id)
            return TextDirectionResolver.firstStrongDirection(in: value) ?? (value.isEmpty ? nil : .ltr)
        }
        var pending: [NodeID] = children(of: id).reversed()
        while let node: NodeID = pending.popLast() {
            if let text: String = self.text(node)?.text {
                if let direction: TextDirection = TextDirectionResolver.firstStrongDirection(in: text) { return direction }
                continue
            }
            if let tag: String = tag(of: node), ["script", "style", "textarea"].contains(tag) || declaredDirection(of: node) != nil { continue }
            pending += children(of: node).reversed()
        }
        return nil
    }
}
