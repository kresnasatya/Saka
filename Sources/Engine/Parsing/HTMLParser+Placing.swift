// MARK: - HTMLParser + Placing

// HTML §13.2.6.1 "appropriate place for inserting a node"
extension HTMLParser {
    func place(_ node: NodeID, at index: Int) {
        let parent: OpenElements.Entry = open.entries[index]
        guard TagCategory.tableStructure.contains(parent.tag), !open.isForeign(at: index), !staysInTable(node) else {
            return dom.append(node, to: dom.holder(of: parent.id))
        }
        placeBesideTable(node, under: index)
    }

    func attach(_ entry: OpenElements.Entry, at parent: Int) {
        guard dom.parent(of: entry.id) == nil else { return }
        place(entry.id, at: parent)
    }

    // "Foster parenting": what a table cannot hold goes in front of it. A table that is still open has no
    // parent yet, so the end of the element around it is the place in front of it.
    private func placeBesideTable(_ node: NodeID, under index: Int) {
        let found: Int? = open.entries[...index].lastIndex(where: { $0.tag == "table" || $0.tag == "template" })
        let holder: Int = max(found ?? 0, base - 1)
        let entry: OpenElements.Entry = open.entries[holder]
        if holder < base || entry.tag == "template" {
            if holder < index { attach(open.entries[holder + 1], at: holder) }
            return dom.append(node, to: dom.holder(of: entry.id))
        }
        if let parent: NodeID = dom.parent(of: entry.id) { return dom.insert(node, before: entry.id, in: parent) }
        dom.append(node, to: dom.holder(of: open.entries[holder - 1].id))
    }

    // HTML §13.2.6.4.9 to §13.2.6.4.14: the parts of a table, white space, comments, and a few elements
    // that show nothing.
    private func staysInTable(_ node: NodeID) -> Bool {
        if let text: DOMTextData = dom.text(node) { return text.text.allSatisfy({ $0.isWhitespace }) }
        guard let element: ElementData = dom.element(node) else { return true }
        if element.tag == "input" { return element.attributes["type"]?.lowercased() == "hidden" }
        return TagCategory.closedInTable.contains(element.tag) || ["form", "script", "style", "template"].contains(element.tag)
    }
}
