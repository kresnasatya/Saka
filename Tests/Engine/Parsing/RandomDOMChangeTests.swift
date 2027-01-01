import Testing

@testable import Engine
@testable import TestSupport

@Suite
@MainActor
struct RandomDOMChangeTests {
    private nonisolated static let names: [String] = ["a", "b", "c"]

    @Test(arguments: 1...12)
    func theTreeAgreesWithASimpleModel(seed: Int) throws {
        let dom: DOMTree = DOMTree()
        var model: DOMModel = DOMModel(root: dom.root)
        var random: RandomNumbers = RandomNumbers(seed: seed)
        for step: Int in 0..<400 {
            let change: String = Self.change(dom, &model, &random)
            try #require(Self.difference(dom, model) == nil, "seed \(seed), step \(step), \(change)")
        }
        #expect(dom.nodeCount < 400)
    }

    // MARK: - Changes

    private static func change(_ dom: DOMTree, _ model: inout DOMModel, _ random: inout RandomNumbers) -> String {
        let parents: [NodeID] = model.nodes.filter({ dom.isElement($0) })
        let node: NodeID = model.nodes[random.next(model.nodes.count)]
        let parent: NodeID = parents[random.next(parents.count)]
        switch random.next(12) {
        case 0...2: return create(dom, &model, &random)
        case 3, 4:
            dom.append(node, to: parent)
            model.insert(node, into: parent)
            return "append \(node) to \(parent)"
        case 5, 6:
            let siblings: [NodeID] = dom.children(of: parent)
            let reference: NodeID = siblings.isEmpty || random.next(4) == 0 ? model.nodes[random.next(model.nodes.count)] : siblings[random.next(siblings.count)]
            dom.insert(node, before: reference, in: parent)
            model.insert(node, into: parent, before: reference)
            return "insert \(node) before \(reference) in \(parent)"
        case 7:
            let isChild: Bool = model.parents[node] == parent
            guard dom.remove(node, from: parent) == isChild else { return "remove said the wrong thing about \(node) in \(parent)" }
            if isChild { model.detach(node) }
            return "remove \(node) from \(parent)"
        case 8:
            guard let old: NodeID = model.parents[node] else { return "nothing" }
            dom.remove(node, from: old)
            model.detach(node)
            return "remove \(node)"
        case 9:
            let nodes: [NodeID] = (0..<random.next(4)).map({ (_: Int) -> NodeID in model.nodes[random.next(model.nodes.count)] })
            dom.setChildren(nodes, of: parent)
            model.replaceChildren(of: parent, with: nodes)
            return "give \(parent) the children \(nodes)"
        case 10: return rename(parent, dom, &model, &random)
        default: return release(node, dom, &model, &random)
        }
    }

    private static func create(_ dom: DOMTree, _ model: inout DOMModel, _ random: inout RandomNumbers) -> String {
        let tag: String = ["p", "iframe", "#text"][random.next(3)]
        let node: NodeID = tag == "#text" ? dom.createText("text") : dom.createElement(tag: tag, attributes: [:])
        #expect(!model.contains(node), "\(node) is given out twice")
        #expect(!model.resting.contains(node), "\(node) did not rest")
        model.add(node)
        return "create \(tag) \(node)"
    }

    private static func rename(_ node: NodeID, _ dom: DOMTree, _ model: inout DOMModel, _ random: inout RandomNumbers) -> String {
        guard random.next(4) > 0 else {
            dom.removeAttribute("id", of: node)
            model.names[node] = nil
            return "take the name of \(node)"
        }
        let name: String = names[random.next(names.count)]
        dom.setAttribute("id", name, of: node)
        model.names[node] = name
        return "name \(node) \(name)"
    }

    private static func release(_ held: NodeID, _ dom: DOMTree, _ model: inout DOMModel, _ random: inout RandomNumbers) -> String {
        if random.next(2) == 0 {
            dom.reuseRestedNodes()
            model.reuseRested()
        }
        #expect(Set(dom.release(keeping: [held])) == model.release(keeping: [held], root: dom.root))
        return "release all but \(held)"
    }

    // MARK: - Comparison

    private static func difference(_ dom: DOMTree, _ model: DOMModel) -> String? {
        for index: Int in 0..<dom.nodeCount {
            let node: NodeID = NodeID(index: index)
            guard dom.contains(node) == model.contains(node) else { return "\(node) is \(dom.contains(node) ? "still there" : "gone")" }
            guard dom.children(of: node) == model.children[node] ?? [] else { return "children of \(node)" }
            guard dom.parent(of: node) == model.parents[node] else { return "parent of \(node)" }
            guard model.contains(node) || dom.node(node) == nil && !dom.isElement(node) && dom.attribute("id", of: node) == nil else { return "\(node) remembers something" }
        }
        guard dom.liveCount == model.nodes.count else { return "count" }
        let iframes: Set<NodeID> = Set(model.nodes.filter({ dom.tag(of: $0) == "iframe" }))
        guard Set(dom.side.index.iframes) == iframes, dom.side.index.iframes.count == iframes.count else { return "iframes" }
        let shown: [NodeID] = Array(model.tree(from: dom.root).dropFirst())
        for name: String in names where dom.element(withID: name, in: dom.root) != shown.first(where: { model.names[$0] == name }) { return "the element named \(name)" }
        return nil
    }
}

// MARK: - RandomNumbers

private struct RandomNumbers {
    private var state: UInt64

    init(seed: Int) {
        self.state = UInt64(seed) &* 0x9E37_79B9_7F4A_7C15 | 1
    }

    mutating func next(_ limit: Int) -> Int {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Int(state >> 33) % limit
    }
}
