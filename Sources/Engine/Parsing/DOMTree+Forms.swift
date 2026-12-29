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

    // HTML §4.10.5.1.16 "radio button group": one tree, one form and one name.
    func radioGroup(of radio: NodeID) -> [NodeID] {
        guard isRadio(radio), let name: String = attribute("name", of: radio), !name.isEmpty else { return [] }
        let owner: NodeID? = form(of: radio)
        return descendants(of: treeRoot(of: radio)).filter({ (other: NodeID) -> Bool in
            other != radio && isRadio(other) && attribute("name", of: other) == name && form(of: other) == owner
        })
    }

    private func isRadio(_ id: NodeID) -> Bool {
        return tag(of: id) == "input" && attribute("type", of: id)?.lowercased() == "radio"
    }

    // MARK: - Options

    // HTML §4.10.7 "list of options"
    func options(of select: NodeID) -> [NodeID] {
        return children(of: select).flatMap({ (child: NodeID) -> [NodeID] in
            tag(of: child) == "optgroup" ? children(of: child) : [child]
        }).filter({ tag(of: $0) == "option" })
    }

    func select(around option: NodeID) -> NodeID? {
        guard let parent: NodeID = parent(of: option) else { return nil }
        let holder: NodeID? = tag(of: parent) == "optgroup" ? self.parent(of: parent) : parent
        return holder.flatMap({ tag(of: $0) == "select" ? $0 : nil })
    }

    // HTML §4.10.7 "selectedness setting algorithm": a drop-down shows its first usable option when none is
    // chosen, unless a script asked for none.
    func selectedOptions(of select: NodeID) -> [NodeID] {
        let options: [NodeID] = options(of: select)
        let chosen: [NodeID] = options.filter({ isChecked($0) })
        if attribute("multiple", of: select) != nil { return chosen }
        if let last: NodeID = chosen.last { return [last] }
        guard isChecked(select), (attribute("size", of: select).flatMap({ Int($0) }) ?? 1) <= 1 else { return [] }
        return options.first(where: { !isDisabledOption($0) }).map({ [$0] }) ?? []
    }

    // HTML §4.10.10 "disabled"
    func isDisabledOption(_ id: NodeID) -> Bool {
        if attribute("disabled", of: id) != nil { return true }
        guard let parent: NodeID = parent(of: id), tag(of: parent) == "optgroup" else { return false }
        return attribute("disabled", of: parent) != nil
    }

    // HTML §4.10.7: a list that changes forgets that a script chose no option.
    func optionListChanged(at parent: NodeID) {
        guard let tag: String = tag(of: parent), tag == "select" || tag == "optgroup",
            let select: NodeID = tag == "select" ? parent : select(around: parent), element(select)?.checkedness == false
        else { return }
        setCheckedness(nil, of: select)
    }

    func setSelected(_ isSelected: Bool, of option: NodeID) {
        if let select: NodeID = select(around: option) {
            setCheckedness(nil, of: select)
            if isSelected, attribute("multiple", of: select) == nil {
                for other: NodeID in options(of: select) { setCheckedness(false, of: other) }
            }
        }
        setCheckedness(isSelected, of: option)
    }

    func setSelectedIndex(_ index: Int, of select: NodeID) {
        let options: [NodeID] = options(of: select)
        for option: NodeID in options { setCheckedness(false, of: option) }
        setCheckedness(options.indices.contains(index) ? nil : false, of: select)
        if options.indices.contains(index) { setCheckedness(true, of: options[index]) }
    }

    // HTML §4.10.10 "text": white space is stripped and collapsed, and scripts are left out.
    func optionText(of id: NodeID) -> String {
        var text: String = ""
        var pending: [NodeID] = [id]
        while let node: NodeID = pending.popLast() {
            text += self.text(node)?.text ?? ""
            if tag(of: node) != "script" { pending += children(of: node).reversed() }
        }
        return text.split(whereSeparator: { " \t\n\u{c}\r".contains($0) || $0 == "\r\n" }).joined(separator: " ")
    }

    func optionValue(of id: NodeID) -> String {
        return attribute("value", of: id) ?? optionText(of: id)
    }
}
