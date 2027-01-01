import Foundation

enum LayoutInvalidation {

    static func childrenChanged(_ node: DOMRef) {
        perform(.childrenChanged(node.id), in: node.dom)
    }

    static func childrenAppend(_ parent: DOMRef, _ child: DOMRef) {
        guard !child.dom.isComment(child.id), parent.shadowRoot == nil, let parent: DOMRef = shownOwner(of: parent) else { return }
        guard let block: LayoutID = ownBlock(parent), !parent.dom.skipsContents(parent.id) else {
            childrenChanged(parent)
            return
        }
        parent.dom.layout?.record(.childrenChanged(parent.id))
        parent.dom.layout?.tree.blockNoteAppendedChildren(block, [child.id])
    }

    static func childrenInsert(
        _ parent: DOMRef,
        _ child: DOMRef,
        before reference: DOMRef
    ) {
        guard !child.dom.isComment(child.id), parent.shadowRoot == nil, let parent: DOMRef = shownOwner(of: parent) else { return }
        guard let block: LayoutID = ownBlock(parent), !parent.dom.skipsContents(parent.id) else {
            childrenChanged(parent)
            return
        }
        parent.dom.layout?.record(.childrenChanged(parent.id))
        parent.dom.layout?.tree.blockNoteInsertedChildren(block, [child.id], before: reference.id)
    }

    private static func shownOwner(of node: DOMRef) -> DOMRef? {
        guard let fragment: DOMFragmentData = node.dom.fragment(node.id) else { return node }
        return fragment.host.map({ node.dom.ref($0) })
    }

    private static func ownBlock(_ node: DOMRef) -> LayoutID? {
        guard let block: LayoutID = nearestBlock(node), node.dom.layout?.tree.domID(of: block) == node.id else { return nil }
        return block
    }

    static func textChanged(_ node: DOMRef) {
        childrenChanged(node)
    }

    static func attributesChanged(_ node: DOMRef) {
        childrenChanged(node)
    }

    static func animatedPropertyChanged(_ node: DOMRef, property: StyleProperty) {
        let affectsSiblings: Bool = property == .display
            || property == .position
            || property == .marginBottom
        perform(.layoutInputChanged(node.id, affectsSiblings: affectsSiblings), in: node.dom)
    }

    static func imageChanged(_ node: DOMRef) {
        perform(.imageChanged(node.id), in: node.dom)
    }

    static func apply(_ edit: LayoutEdit, in dom: DOMTree) {
        switch edit {
        case .childrenChanged(let id):
            markChildren(dom.ref(id))
        case .imageChanged(let id):
            markImage(dom.ref(id))
        case .layoutInputChanged(let id, let affectsSiblings):
            markLayoutInput(dom.ref(id), affectsSiblings: affectsSiblings)
        }
    }

    static func childrenChanged(_ id: NodeID, in tree: inout LayoutTree) {
        guard let block: LayoutID = nearestBlock(id, in: tree) else { return }
        tree.blockMarkChildrenDirty(block)
    }

    private static func nearestBlock(_ id: NodeID, in tree: LayoutTree) -> LayoutID? {
        if let layout: LayoutID = tree.primaryLayout(for: id), let block: LayoutID = nearestBlock(from: layout, in: tree) { return block }
        var ancestor: NodeID? = tree.inputs.parent(id)
        while let parent: NodeID = ancestor {
            if let layout: LayoutID = tree.primaryLayout(for: parent), tree.isBlock(layout) { return layout }
            ancestor = tree.inputs.parent(parent)
        }
        return nil
    }

    private static func nearestBlock(from start: LayoutID, in tree: LayoutTree) -> LayoutID? {
        var current: LayoutID? = start
        while let id: LayoutID = current {
            if tree.isBlock(id) { return id }
            current = tree.parentID(of: id)
        }
        return nil
    }

    static func nearestBlock(_ node: DOMRef) -> LayoutID? {
        let dom: DOMTree = node.dom
        if let id: LayoutID = node.layoutID, let block: LayoutID = nearestBlock(from: id, in: dom) { return block }
        var ancestor: DOMRef? = node.flatParent
        while let parent: DOMRef = ancestor {
            if let id: LayoutID = parent.layoutID, dom.layout?.tree.isBlock(id) == true { return id }
            ancestor = parent.flatParent
        }
        return nil
    }

    private static func nearestBlock(from start: LayoutID, in dom: DOMTree) -> LayoutID? {
        var current: LayoutID? = start
        while let id: LayoutID = current {
            if dom.layout?.tree.isBlock(id) == true { return id }
            current = dom.layout?.tree.parentID(of: id)
        }
        return nil
    }

    // MARK: - Marking

    private static func perform(_ edit: LayoutEdit, in dom: DOMTree) {
        dom.layout?.record(edit)
        apply(edit, in: dom)
    }

    private static func markChildren(_ node: DOMRef) {
        guard let block: LayoutID = nearestBlock(node) else { return }
        node.dom.layout?.tree.blockMarkChildrenDirty(block)
    }

    private static func markImage(_ node: DOMRef) {
        if let id: LayoutID = node.layoutID, case .embed(.image) = node.dom.layout?.tree.kind(id) {
            node.dom.layout?.tree.markField(.width, at: id)
            node.dom.layout?.tree.markField(.height, at: id)
        }
        markChildren(node)
    }

    private static func markLayoutInput(_ node: DOMRef, affectsSiblings: Bool) {
        let dom: DOMTree = node.dom
        guard let block: LayoutID = nearestBlock(node) else { return }
        dom.layout?.tree.blockMarkChildrenDirty(block)

        guard affectsSiblings, let around: LayoutID = dom.layout?.tree.parentID(of: block),
            let parent: LayoutID = nearestBlock(from: around, in: dom)
        else { return }
        dom.layout?.tree.blockMarkChildrenDirty(parent)
    }
}
