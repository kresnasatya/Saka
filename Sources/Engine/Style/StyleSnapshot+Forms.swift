// MARK: - StyleSnapshot form state

extension StyleSnapshot {
    // HTML §4.16.3 ":checked"
    func isChecked(_ index: Int) -> Bool {
        let node: StyleNode = node(index)
        switch node.content.tag {
        case "input": return node.state.isChecked && ["checkbox", "radio"].contains(node.content.attributes["type"]?.lowercased())
        case "option": return isSelected(index)
        default: return false
        }
    }

    // HTML §4.16.3 ":required" and ":optional": nil is for elements that are neither.
    func isRequired(_ index: Int) -> Bool? {
        let content: StyleContent = node(index).content
        return FieldValidity.appliesRequired(to: content.tag, type: content.attributes["type"]) ? has("required", index) : nil
    }

    // HTML §4.16.3 ":disabled" and ":enabled"
    func canBeDisabled(_ index: Int) -> Bool {
        return ["button", "input", "select", "textarea", "optgroup", "option", "fieldset"].contains(node(index).content.tag)
    }

    // HTML §4.15 "actually disabled"
    func isDisabled(_ index: Int) -> Bool {
        guard canBeDisabled(index) else { return false }
        if has("disabled", index) { return true }
        switch node(index).content.tag {
        case "optgroup": return false
        case "option": return parent(of: index).map({ node($0).content.tag == "optgroup" && has("disabled", $0) }) ?? false
        default: return isInDisabledFieldset(index)
        }
    }

    // HTML §4.10.15: the first legend of a disabled fieldset stays usable.
    private func isInDisabledFieldset(_ index: Int) -> Bool {
        var child: Int = index
        while let parent: Int = parent(of: child) {
            if node(parent).content.tag == "fieldset", has("disabled", parent),
                children(of: parent).first(where: { node($0.index).content.tag == "legend" })?.index != child
            {
                return true
            }
            child = parent
        }
        return false
    }

    // HTML §4.10.7 "ask for a reset": a drop-down always has a chosen option.
    private func isSelected(_ index: Int) -> Bool {
        guard let select: Int = select(around: index), !has("multiple", select) else { return node(index).state.isChecked }
        let options: [Int] = options(of: select)
        if let chosen: Int = options.last(where: { node($0).state.isChecked }) { return chosen == index }
        guard node(select).state.isChecked, (node(select).content.attributes["size"].flatMap({ Int($0) }) ?? 1) <= 1 else { return false }
        return options.first(where: { !isDisabled($0) }) == index
    }

    private func select(around option: Int) -> Int? {
        guard let parent: Int = parent(of: option) else { return nil }
        let holder: Int? = node(parent).content.tag == "optgroup" ? self.parent(of: parent) : parent
        return holder.flatMap({ node($0).content.tag == "select" ? $0 : nil })
    }

    private func options(of select: Int) -> [Int] {
        return children(of: select).flatMap({ (child: NodeID) -> [NodeID] in
            node(child.index).content.tag == "optgroup" ? children(of: child.index) : [child]
        }).map({ $0.index }).filter({ node($0).content.tag == "option" })
    }

    private func has(_ attribute: String, _ index: Int) -> Bool {
        return node(index).content.attributes[attribute] != nil
    }
}
