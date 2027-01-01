import Foundation

// MARK: - Hit testing

extension LaidOutDocument {
    private var hitTester: HitTester {
        return HitTester(
            source: ScrolledTree(tree: tree, offsets: dom.side.scrollOffsets),
            receivesPointer: { PointerEvents.used(by: $0, in: dom) == .auto }
        )
    }

    func hitTest(_ id: LayoutID, x: CGFloat, y: CGFloat) -> LayoutHit? {
        return hitTester.hitTest(id, x: x, y: y)
    }

    func hits(_ id: LayoutID, x: CGFloat, y: CGFloat) -> [LayoutHit] {
        return hitTester.hits(id, x: x, y: y)
    }

    func canBeHit(_ node: NodeID) -> Bool {
        return hitTester.canBeHit(node)
    }

    func linkHref(_ id: LayoutID, x: CGFloat, y: CGFloat) -> String? {
        let inputs: LayoutInputs = tree.inputs
        var current: NodeID? = hitTest(id, x: x, y: y)?.dom
        while let node = current {
            if inputs.tag(node) == "a", let href = inputs.attributes(node)["href"] {
                return href
            }
            current = inputs.parent(node)
        }
        return nil
    }
}
