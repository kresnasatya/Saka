import Foundation

// MARK: - StyleSnapshot

struct StyleSnapshot {
    var nodes: [StyleNode?]
    var root: Int
    var revision: UInt64
    var isQuirky: Bool

    func index(of id: NodeID) -> Int? {
        return id.index < nodes.count && nodes[id.index] != nil ? id.index : nil
    }

    func node(_ index: Int) -> StyleNode {
        guard let node: StyleNode = nodes[index] else {
            preconditionFailure("style snapshot index points at a hole")
        }
        return node
    }

    func parent(of index: Int) -> Int? {
        return nodes[index]?.identity.parent?.index
    }

    func previousElement(of index: Int) -> Int? {
        return nodes[index]?.previousElement?.index
    }

    func children(of index: Int) -> [NodeID] {
        guard let children: [NodeID] = nodes[index]?.identity.children else {
            preconditionFailure("style snapshot index points at a hole")
        }
        return children
    }

    func isElement(_ index: Int) -> Bool {
        return nodes[index]?.content.tag != nil
    }

    func host(of index: Int) -> Int? {
        return nodes[index]?.content.tag == nil ? nodes[index]?.identity.border?.index : nil
    }

    // DOM §4.8: the shadow root of a host.
    func shadowRoot(of index: Int) -> NodeID? {
        return nodes[index]?.content.tag != nil ? nodes[index]?.identity.border : nil
    }

    // CSS Shadow 1 §4.1: a shadow tree is shown in place of the children of its host.
    func flatChildren(of index: Int) -> [NodeID] {
        guard let root: NodeID = shadowRoot(of: index) else { return children(of: index) }
        return children(of: root.index)
    }

    // DOM §4.8: the shadow root that holds the tree a node is in, if it is in one.
    func shadowRoot(around index: Int) -> NodeID? {
        var top: Int = index
        while let parent: NodeID = nodes[top]?.identity.parent { top = parent.index }
        guard nodes[top]?.content.tag == nil, nodes[top]?.identity.border != nil else { return nil }
        return NodeID(index: top)
    }

    func flatParent(of index: Int) -> Int? {
        guard let parent: NodeID = nodes[index]?.identity.parent else { return host(of: index) }
        guard nodes[parent.index]?.content.tag == nil else { return parent.index }
        return nodes[parent.index]?.identity.border?.index ?? parent.index
    }

    mutating func linkChildren(of index: Int) {
        var previous: NodeID? = nil
        for child: NodeID in children(of: index) {
            nodes[child.index]?.previousElement = previous
            if nodes[child.index]?.content.tag != nil { previous = child }
        }
    }

    func preorder(from index: Int, into order: inout [Int]) {
        var pending: [Int] = [index]
        while let index: Int = pending.popLast() {
            order.append(index)
            pending.append(contentsOf: children(of: index).reversed().lazy.map({ $0.index }))
            if let root: NodeID = node(index).identity.border, host(of: index) == nil {
                pending.append(root.index)
            }
        }
    }
}

// MARK: - StyleNode

struct StyleNode {
    var identity: StyleIdentity
    var content: StyleContent
    var state: StyleState
    var previousElement: NodeID?
}

struct StyleIdentity {
    var id: NodeID
    var parent: NodeID?
    var children: [NodeID]
    // DOM §4.8: from a host to its shadow root, and from a shadow root to its host.
    var border: NodeID?
}

struct StyleContent {
    var tag: String?
    var attributes: [String: String]
    var text: String?
}

struct StyleState: Equatable {
    var interaction: InteractionFlags
    var isChecked: Bool
    var satisfiedHas: Set<Int>
    var isValid: Bool?
}
