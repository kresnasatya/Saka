import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct LayoutTreeTests {
    private func makeTree() -> LayoutTree {
        return LayoutTree(dom: DOMTree())
    }

    @Test func appendGivesUniqueMonotonicIDs() {
        var tree: LayoutTree = makeTree()
        let first: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.dom.root,
            parent: nil,
            previous: nil
        )
        let second: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.dom.root,
            parent: nil,
            previous: nil
        )

        #expect(first.raw == 1)
        #expect(second.raw == 2)
        #expect(first != second)
        #expect(tree.primaryLayout(for: tree.dom.root)?.raw == 0)
    }

    @Test func removeSubtreeLeavesAHoleThatIsNeverReused() {
        var tree: LayoutTree = makeTree()
        let parent: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.dom.root,
            parent: nil,
            previous: nil
        )
        let child: LayoutID = tree.append(
            kind: .text(TextData(payload: TextPayload(word: "hello", display: nil, fontOverride: nil), fragment: nil, metrics: TextMetrics(width: 0, whiteSpace: .normal))),
            dom: tree.dom.root,
            parent: parent,
            previous: nil
        )
        tree.setChildren([child], of: parent)

        tree.removeSubtree(parent)

        #expect(!tree.contains(parent))
        #expect(!tree.contains(child))

        let next: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.dom.root,
            parent: nil,
            previous: nil
        )
        #expect(next.raw > child.raw)
    }

    @Test func movingAFloatKeepsTheStorageOfItsRegistry() {
        var tree: LayoutTree = makeTree()
        let box: LayoutID = LayoutID(raw: 1)
        for raw in 1...64 {
            tree[document: tree.rootID].floats.anchors[LayoutID(raw: raw)] = Point(x: 0, y: 0)
        }
        let before: UInt = unsafeBitCast(tree[document: tree.rootID].floats.anchors, to: UInt.self)

        tree[document: tree.rootID].floats.anchors[box] = Point(x: 5, y: 7)

        let after: UInt = unsafeBitCast(tree[document: tree.rootID].floats.anchors, to: UInt.self)
        #expect(after == before)
        #expect(tree[document: tree.rootID].floats.anchors[box] == Point(x: 5, y: 7))
        #expect(tree[document: tree.rootID].floats.anchors.count == 64)
    }

    @Test func setChildrenUpdatesParentsAndBumpsTheLinkVersion() {
        var tree: LayoutTree = makeTree()
        let parent: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.dom.root,
            parent: nil,
            previous: nil
        )
        let first: LayoutID = tree.append(
            kind: .line(LineData()),
            dom: tree.dom.root,
            parent: parent,
            previous: nil
        )
        let second: LayoutID = tree.append(
            kind: .line(LineData()),
            dom: tree.dom.root,
            parent: parent,
            previous: nil
        )

        tree.setChildren([first], of: parent)
        #expect(tree[node: first].links.parent == parent)
        #expect(tree[node: parent].links.versions.children == 1)

        tree.setChildren([first, second], of: parent)
        #expect(tree[node: second].links.parent == parent)
        #expect(tree.children(of: parent) == [first, second])
        #expect(tree[node: parent].links.versions.children == 2)
    }
}
