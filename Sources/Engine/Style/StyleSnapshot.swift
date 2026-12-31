import Foundation

// MARK: - StyleSnapshot

struct StyleSnapshot {
    var nodes: [StyleNode?]
    var root: Int
    var revision: UInt64

    func index(of id: NodeID) -> Int? {
        let index: Int = Int(id.raw)
        return index < nodes.count && nodes[index] != nil ? index : nil
    }

    func node(_ index: Int) -> StyleNode {
        guard let node: StyleNode = nodes[index] else {
            preconditionFailure("style snapshot index points at a hole")
        }
        return node
    }

    func parent(of index: Int) -> Int? {
        return node(index).identity.parent
    }

    func previousElement(of index: Int) -> Int? {
        return node(index).previousElement
    }

    func children(of index: Int) -> [Int] {
        return node(index).identity.children
    }

    func host(of index: Int) -> Int? {
        let node: StyleNode = node(index)
        return node.content.tag == nil ? node.identity.border : nil
    }

    mutating func linkChildren(of index: Int) {
        var previous: Int? = nil
        for child: Int in children(of: index) {
            nodes[child]?.previousElement = previous
            if nodes[child]?.content.tag != nil { previous = child }
        }
    }

    func preorder(from index: Int, into order: inout [Int]) {
        var pending: [Int] = [index]
        while let index: Int = pending.popLast() {
            order.append(index)
            pending.append(contentsOf: children(of: index).reversed())
            if let root: Int = node(index).identity.border, host(of: index) == nil {
                pending.append(root)
            }
        }
    }
}

// MARK: - StyleNode

struct StyleNode {
    var identity: StyleIdentity
    var content: StyleContent
    var state: StyleState
    var previousElement: Int?
}

struct StyleIdentity {
    var id: NodeID
    var parent: Int?
    var children: [Int]
    // DOM §4.8: from a host to its shadow root, and from a shadow root to its host.
    var border: Int?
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
