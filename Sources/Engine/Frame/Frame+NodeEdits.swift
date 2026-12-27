// MARK: - NodeEditOutcome

enum NodeEditOutcome: Int {
    case done
    case wrongPlace
    case notAChild
}

// MARK: - Frame node edits

extension Frame {
    // DOM §4.2.3 "ensure pre-insert validity"
    func checkInsertion(of nodes: [NodeID], into parent: NodeID, before reference: NodeID?) -> NodeEditOutcome {
        // DOM §4.2.3: only a document holds a doctype.
        guard dom.isDocument(parent) || !nodes.contains(where: { dom.doctype($0) != nil }) else { return .wrongPlace }
        guard dom.canHaveChildren(parent), !nodes.contains(where: { dom.isInclusiveAncestor($0, of: parent) }) else { return .wrongPlace }
        guard let reference: NodeID else { return .done }
        return dom.parent(of: reference) == parent ? .done : .notAChild
    }

    func insertNodes(_ nodes: [NodeID], into parent: NodeID, before reference: NodeID?) -> NodeEditOutcome {
        let outcome: NodeEditOutcome = checkInsertion(of: nodes, into: parent, before: reference)
        guard outcome == .done else { return outcome }
        var movesStylesheets: Bool = false
        for node: NodeID in nodes {
            let oldParent: NodeID? = dom.parent(of: node)
            place(node, in: parent, before: reference)
            movesStylesheets = movesStylesheets || oldParent.map({ touchesStylesheets(dom.ref($0)) }) == true
        }
        markStructureChanged()
        for node: NodeID in nodes { runNewScripts(in: dom.ref(node)) }
        loadImagesOfOtherDocuments(in: nodes)
        if movesStylesheets || nodes.contains(where: { touchesStylesheets(dom.ref($0)) }) {
            reloadStylesheets()
        }
        syncIframes()
        for node: NodeID in nodes { setNeedsStyleSubtree(dom.ref(node)) }
        return .done
    }

    // HTML §4.8.4.3.2: moving to the document of the page starts the images that had to wait.
    private func loadImagesOfOtherDocuments(in nodes: [NodeID]) {
        guard dom.links.documents.hasOthers else { return }
        for node: NodeID in nodes { loadNewImages(in: node) }
    }

    private func place(_ node: NodeID, in parent: NodeID, before reference: NodeID?) {
        let oldParent: NodeID? = dom.parent(of: node)
        if let reference: NodeID {
            dom.insert(node, before: reference, in: parent)
        } else {
            dom.append(node, to: parent)
        }
        if let oldParent, oldParent != parent {
            LayoutInvalidation.childrenChanged(dom.ref(oldParent))
            setNeedsStyle(dom.ref(oldParent))
        }
        if oldParent == parent {
            LayoutInvalidation.childrenChanged(dom.ref(parent))
        } else if let reference: NodeID {
            LayoutInvalidation.childrenInsert(dom.ref(parent), dom.ref(node), before: dom.ref(reference))
        } else {
            LayoutInvalidation.childrenAppend(dom.ref(parent), dom.ref(node))
        }
    }

    func removeNode(_ child: NodeID, from parent: NodeID) -> NodeEditOutcome {
        let removesStylesheets: Bool = touchesStylesheets(dom.ref(child))
        guard dom.remove(child, from: parent) else { return .notAChild }
        LayoutInvalidation.childrenChanged(dom.ref(parent))
        markStructureChanged()
        if removesStylesheets {
            reloadStylesheets()
        }
        syncIframes()
        setNeedsStyle(dom.ref(parent))
        return .done
    }

    // DOM §4.2.3 "replace all"
    func replaceChildren(of parent: NodeID, with children: [NodeID]) -> NodeEditOutcome {
        guard checkInsertion(of: children, into: parent, before: nil) == .done else { return .wrongPlace }
        let oldParents: [NodeID] = children.compactMap({ dom.parent(of: $0) }).filter({ $0 != parent })
        let replacesStylesheets: Bool = touchesStylesheets(dom.ref(parent))
        dom.setChildren(children, of: parent)
        for oldParent: NodeID in oldParents + [parent] {
            LayoutInvalidation.childrenChanged(dom.ref(oldParent))
        }
        markStructureChanged()
        for child: NodeID in children { runNewScripts(in: dom.ref(child)) }
        loadImagesOfOtherDocuments(in: children)
        if replacesStylesheets || touchesStylesheets(dom.ref(parent)) || oldParents.contains(where: { touchesStylesheets(dom.ref($0)) }) {
            reloadStylesheets()
        }
        syncIframes()
        setNeedsStyle(dom.ref(parent))
        for child: NodeID in children { setNeedsStyleSubtree(dom.ref(child)) }
        return .done
    }
}
