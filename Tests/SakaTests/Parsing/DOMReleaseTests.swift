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

    @Test func aFreedNumberIsNeverUsedAgain() {
        let dom: DOMTree = DOMTree()
        let loose: NodeID = tree(in: dom, parent: nil)
        _ = dom.release(keeping: [])
        let next: NodeID = dom.createElement(tag: "b", attributes: [:])
        #expect(next.raw > loose.raw && !dom.contains(loose))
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
        #expect(dom.side.embeds.iframes == [loose])
        _ = dom.release(keeping: [])
        #expect(dom.side.embeds.iframes.isEmpty)
    }

    private func tree(in dom: DOMTree, parent: NodeID?) -> NodeID {
        let id: NodeID = dom.createElement(tag: "p", attributes: [:])
        dom.append(dom.createText("text"), to: id)
        if let parent: NodeID { dom.append(id, to: parent) }
        return id
    }
}
