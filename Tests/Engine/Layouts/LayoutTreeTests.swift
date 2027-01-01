import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LayoutTreeTests {
    private func makeTree() -> LayoutTree {
        return LayoutTree(dom: DOMTree())
    }

    @Test func aTreeDoesNotKeepItsDOMAlive() {
        weak var released: DOMTree?
        let tree: LayoutTree
        do {
            let dom: DOMTree = DOMTree()
            released = dom
            tree = LayoutTree(dom: dom)
        }

        #expect(released == nil)
        #expect(tree.primaryLayout(for: tree.domID(of: tree.rootID)) == tree.rootID)
    }

    @Test func appendGivesUniqueMonotonicIDs() {
        var tree: LayoutTree = makeTree()
        let first: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.domID(of: tree.rootID),
            parent: nil,
            previous: nil
        )
        let second: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.domID(of: tree.rootID),
            parent: nil,
            previous: nil
        )

        #expect(first.raw == 1)
        #expect(second.raw == 2)
        #expect(first != second)
        #expect(tree.primaryLayout(for: tree.domID(of: tree.rootID))?.raw == 0)
    }

    @Test func aRemovedPlaceIsUsedAgainByAnotherBox() {
        var tree: LayoutTree = makeTree()
        let parent: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.domID(of: tree.rootID),
            parent: nil,
            previous: nil
        )
        let child: LayoutID = tree.append(
            kind: .text(TextData(payload: TextPayload(word: "hello", display: nil, fontOverride: nil), fragment: nil, metrics: TextMetrics(width: 0, whiteSpace: .normal))),
            dom: tree.domID(of: tree.rootID),
            parent: parent,
            previous: nil
        )
        tree.setChildren([child], of: parent)
        let before: LayoutHandle = tree.handle(parent)

        tree.removeSubtree(parent)

        #expect(!tree.contains(parent))
        #expect(!tree.contains(child))

        let next: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.domID(of: tree.rootID),
            parent: nil,
            previous: nil
        )
        #expect(next == parent || next == child)
        #expect(tree.resolve(before) == nil)
        #expect(tree.resolve(tree.handle(next)) == next)
    }

    @Test func aRemovedPayloadIsReleasedAndItsPlaceUsedAgain() throws {
        var tree: LayoutTree = makeTree()
        weak var face: NamedFace? = nil
        let parent: LayoutID = tree.append(kind: .block(BlockData()), dom: tree.domID(of: tree.rootID), parent: nil, previous: nil)
        do {
            let named: NamedFace = NamedFace()
            face = named
            let payload: TextPayload = TextPayload(word: "gone", display: nil, fontOverride: BrowserFont(face: named))
            let text: LayoutID = tree.append(
                kind: .text(TextData(payload: payload, fragment: nil, metrics: TextMetrics(width: 0, whiteSpace: .normal))),
                dom: tree.domID(of: tree.rootID), parent: parent, previous: nil
            )
            tree.setChildren([text], of: parent)
        }
        #expect(face != nil)

        tree.removeSubtree(parent)

        #expect(face == nil)
        let next: LayoutID = tree.append(kind: .block(BlockData()), dom: tree.domID(of: tree.rootID), parent: nil, previous: nil)
        #expect(tree[block: next].content.inlineItems.isEmpty && tree[block: next].paint.style == nil)
    }

    @Test func aCopyOfTheTreeDoesNotFollowTheOriginal() {
        var tree: LayoutTree = makeTree()
        let block: LayoutID = tree.append(kind: .block(BlockData()), dom: tree.domID(of: tree.rootID), parent: nil, previous: nil)
        let line: LayoutID = tree.append(kind: .line(LineData()), dom: tree.domID(of: tree.rootID), parent: block, previous: nil)
        let copy: LayoutTree = tree

        tree[block: block].sizing.contentHeight = 7
        tree[line: line].paint.generation = 3
        let margin: Size = tree[document: tree.rootID].page.margin
        tree[document: tree.rootID].page.margin = Size(width: margin.width + 1, height: margin.height)

        #expect(copy[block: block].sizing.contentHeight == 0)
        #expect(copy[line: line].paint.generation == 0)
        #expect(copy[document: copy.rootID].page.margin == margin)
        #expect(tree[block: block].sizing.contentHeight == 7)
    }

    @Test func movingAFloatKeepsTheStorageOfItsRegistry() {
        var tree: LayoutTree = makeTree()
        let box: LayoutID = LayoutID(raw: 1)
        for raw in 1...64 {
            tree[document: tree.rootID].floats.anchors[LayoutID(index: raw)] = Point(x: 0, y: 0)
        }
        let before: UInt = unsafeBitCast(tree[document: tree.rootID].floats.anchors, to: UInt.self)

        tree[document: tree.rootID].floats.anchors[box] = Point(x: 5, y: 7)

        let after: UInt = unsafeBitCast(tree[document: tree.rootID].floats.anchors, to: UInt.self)
        #expect(after == before)
        #expect(tree[document: tree.rootID].floats.anchors[box] == Point(x: 5, y: 7))
        #expect(tree[document: tree.rootID].floats.anchors.count == 64)
    }

    @Test func setChildrenUpdatesParents() {
        var tree: LayoutTree = makeTree()
        let parent: LayoutID = tree.append(
            kind: .block(BlockData()),
            dom: tree.domID(of: tree.rootID),
            parent: nil,
            previous: nil
        )
        let first: LayoutID = tree.append(
            kind: .line(LineData()),
            dom: tree.domID(of: tree.rootID),
            parent: parent,
            previous: nil
        )
        let second: LayoutID = tree.append(
            kind: .line(LineData()),
            dom: tree.domID(of: tree.rootID),
            parent: parent,
            previous: nil
        )

        tree.setChildren([first], of: parent)
        #expect(tree[node: first].links.parent == parent)

        tree.setChildren([first, second], of: parent)
        #expect(tree[node: second].links.parent == parent)
        #expect(tree.children(of: parent) == [first, second])
    }
}

// MARK: - NamedFace

private final class NamedFace: FontFace {
    let size: CGFloat = 10
    let metrics: FontMetrics = FontMetrics(ascent: 8, descent: 2, leading: 0)
    let xHeight: CGFloat = 5

    func advance(of text: String) -> CGFloat { return 1 }
    func caretOffsets(_ text: String) -> [CGFloat] { return [] }
    func inkBounds(of text: String) -> Rect { return Rect(left: 0, top: 0, right: 0, bottom: 0) }
    func outline(of text: String) -> BrowserPath { return BrowserPath() }
    func isEqual(to other: any FontFace) -> Bool { return self === other }
}
