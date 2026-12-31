import Testing

@testable import Engine

@Suite
@MainActor
struct DOMReleaseTests {
    @Test func onlyNodesOutsideThePageAndTheKeptTreesAreFreed() {
        let dom: DOMTree = DOMTree()
        let shown: NodeID = tree(in: dom, parent: dom.root)
        let held: NodeID = tree(in: dom, parent: nil)
        let loose: NodeID = tree(in: dom, parent: nil)
        let looseText: NodeID = dom.children(of: loose)[0]

        let freed: [NodeID] = dom.release(keeping: [dom.children(of: held)[0]])

        #expect(Set(freed) == [loose, looseText])
        #expect(dom.liveCount == 5)
        #expect(dom.text(dom.children(of: shown)[0])?.text == "text")
        #expect(dom.tag(of: held) == "p" && dom.text(dom.children(of: held)[0])?.text == "text")
    }

    @Test func aFreedNodeReadsAsMissingAndCannotBeChanged() {
        let dom: DOMTree = DOMTree()
        let loose: NodeID = tree(in: dom, parent: nil)
        dom.ref(loose).element?.scrollOffsetY = 5
        dom.ref(loose).element?.backgroundImageSource = "a.png"
        _ = dom.release(keeping: [])
        let revision: UInt64 = dom.revision

        dom.setAttribute("id", "x", of: loose)
        dom.append(loose, to: dom.root)
        dom.append(dom.root, to: loose)

        #expect(!dom.contains(loose) && dom.node(loose) == nil && !dom.isElement(loose) && !dom.isText(loose))
        #expect(dom.ref(loose).element == nil && dom.attribute("id", of: loose) == nil)
        #expect(dom.children(of: dom.root).isEmpty && dom.parent(of: loose) == nil)
        #expect(dom.side.scrollOffsets.isEmpty && dom.side.images.backgroundSources.isEmpty)
        #expect(dom.revision == revision)
    }

    @Test func aFreedNumberRestsBeforeItIsUsedAgain() {
        let dom: DOMTree = DOMTree()
        let loose: NodeID = dom.createElement(tag: "i", attributes: ["id": "old"])
        let animation: any Animation = NumericAnimation(animatedProperty: .opacity, oldValue: 1, newValue: 0, timing: FrameTiming(totalFrames: 9, easing: .linear))
        dom.setAnimations([.property(.opacity): animation], of: loose)
        dom.ref(loose).element?.scrollOffsetY = 5
        dom[style: loose].apply(["color": "red"])
        _ = dom.release(keeping: [])
        let next: NodeID = dom.createElement(tag: "b", attributes: [:])
        #expect(next.raw > loose.raw && !dom.contains(loose))
        let before: UInt64 = dom.revision

        dom.reuseRestedNodes()
        let again: NodeID = dom.createText("new")

        #expect(again == loose && dom.contains(again))
        #expect(dom.text(again)?.text == "new" && !dom.isElement(again) && dom.children(of: again).isEmpty && dom.parent(of: again) == nil)
        #expect(dom.animations(of: again).isEmpty && dom.side.scrollOffsets.isEmpty && dom.element(withID: "old", in: dom.root) == nil)
        #expect(dom[style: again].computed == .initial)
        #expect(dom.changeRevision(of: again) > before)
        #expect(dom.createElement(tag: "u", attributes: [:]).raw > next.raw)
    }

    @Test func freedNodesDoNotShareAStyle() {
        let dom: DOMTree = DOMTree()
        let first: NodeID = tree(in: dom, parent: nil)
        let second: NodeID = tree(in: dom, parent: nil)
        _ = dom.release(keeping: [])

        dom[style: first].apply(["color": "red"])

        #expect(dom[style: second].computed == .initial)
    }

    @Test func aPageThatKeepsReplacingNodesDoesNotGrow() {
        let dom: DOMTree = DOMTree()
        for _ in 0..<200 {
            dom.setChildren((0..<20).map({ _ in tree(in: dom, parent: nil) }), of: dom.root)
            guard dom.isReleaseDue else { continue }
            dom.reuseRestedNodes()
            _ = dom.release(keeping: [])
        }
        #expect(dom.nodeCount < 1_000)
        #expect(dom.children(of: dom.root).count == 20)
    }

    @Test func keepingAMissingNodeIsHarmless() {
        let dom: DOMTree = DOMTree()
        let loose: NodeID = tree(in: dom, parent: nil)
        _ = dom.release(keeping: [])
        #expect(dom.release(keeping: [loose, NodeID(raw: 9999)]).isEmpty)
        #expect(dom.liveCount == 1)
    }

    @Test func aReleaseIsOnlyDueAfterThePageHasGrown() {
        let dom: DOMTree = DOMTree()
        #expect(!dom.isReleaseDue)
        for _ in 0..<200 { _ = tree(in: dom, parent: nil) }
        #expect(dom.isReleaseDue)
        _ = dom.release(keeping: [])
        #expect(!dom.isReleaseDue)
        for _ in 0..<200 { _ = tree(in: dom, parent: dom.root) }
        _ = dom.release(keeping: [])
        for _ in 0..<100 { _ = tree(in: dom, parent: nil) }
        #expect(!dom.isReleaseDue)
    }

    @Test func aFreedIframeIsNoLongerLookedFor() {
        let dom: DOMTree = DOMTree()
        let loose: NodeID = dom.createElement(tag: "iframe", attributes: [:])
        #expect(dom.side.index.iframes == [loose])
        _ = dom.release(keeping: [])
        #expect(dom.side.index.iframes.isEmpty)
    }

    private func tree(in dom: DOMTree, parent: NodeID?) -> NodeID {
        let id: NodeID = dom.createElement(tag: "p", attributes: [:])
        dom.append(dom.createText("text"), to: id)
        if let parent: NodeID { dom.append(id, to: parent) }
        return id
    }
}
