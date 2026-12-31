import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct StyleStoreTests {
    @Test func aStyleChangeIsNotAChangeOfThePage() {
        let dom: DOMTree = DOMTree()
        let node: NodeID = dom.createElement(tag: "p", attributes: [:])
        let page: UInt64 = dom.revision
        let change: UInt64 = dom.changeRevision(of: node)
        let style: UInt64 = dom.styleRevision(of: node)

        dom[style: node].apply(["width": "10px"])

        #expect(dom.styleRevision(of: node) == style + 1)
        #expect(dom.revision == page && dom.changeRevision(of: node) == change)
    }

    @Test func theEpochCountsEachChangeOfItsOwnPage() {
        let dom: DOMTree = DOMTree()
        let other: DOMTree = DOMTree()
        let node: NodeID = dom.createElement(tag: "p", attributes: [:])
        let before: UInt64 = dom.styleEpoch

        dom.ref(node).style.set(.length(10), for: .width)
        dom[style: dom.root].apply(["color": "red"])
        #expect(dom.styleEpoch == before + 2)

        dom.ref(node).style.set(.length(10), for: .width)
        dom[style: node].markAll()
        #expect(dom.styleEpoch == before + 2)
        #expect(other.styleEpoch == 0)
    }

    @Test func addingAndFreeingNodesKeepsTheEpoch() {
        let dom: DOMTree = DOMTree()
        let loose: NodeID = dom.createElement(tag: "p", attributes: [:])
        dom[style: loose].apply(["width": "10px"])
        let before: UInt64 = dom.styleEpoch

        _ = dom.release(keeping: [])
        dom.reuseRestedNodes()
        let again: NodeID = dom.createElement(tag: "p", attributes: [:])

        #expect(again == loose)
        #expect(dom.styleEpoch == before)
    }

    @Test func aCopyOfAStyleDoesNotFollowTheNode() {
        let dom: DOMTree = DOMTree()
        dom[style: dom.root].apply(["width": "10px"])
        let copy: StyleFields = dom[style: dom.root]

        dom[style: dom.root].apply(["width": "20px"])

        #expect(copy.computed.box.size.width == .px(10))
        #expect(dom[style: dom.root].computed.box.size.width == .px(20))
    }
}
