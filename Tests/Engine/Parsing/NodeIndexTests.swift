import Testing

@testable import Engine
@testable import TestSupport

@Suite
@MainActor
struct NodeIndexTests {
    private static let key: AnimationKey = .property(.opacity)

    // MARK: - Animations

    @Test func aNodeIsListedWhileItHasAnimations() {
        let dom: DOMTree = DOMTree()
        let box: NodeID = Self.element("a", in: dom)
        #expect(dom.animatedNodes.isEmpty)

        #expect(dom.addAnimation(Self.animation(), key: Self.key, of: box))
        #expect(dom.addAnimation(Self.animation(), key: .keyframes("grow", .opacity), of: box))
        #expect(dom.animatedNodes == [box])

        dom.removeAnimation(Self.key, from: box)
        #expect(dom.animatedNodes == [box])
        dom.removeAnimation(.keyframes("grow", .opacity), from: box)
        #expect(dom.animatedNodes.isEmpty)

        dom.setAnimations([Self.key: Self.animation()], of: box)
        #expect(dom.animatedNodes == [box])
        dom.setAnimations([:], of: box)
        #expect(dom.animatedNodes.isEmpty)
    }

    // DOM §4.8 "shadow-including tree order"
    @Test func animatedNodesComeInTreeOrder() throws {
        let dom: DOMTree = DOMTree()
        let last: NodeID = Self.element("last", in: dom)
        let host: NodeID = dom.createElement(tag: "p", attributes: [:])
        dom.insert(host, before: last, in: dom.root)
        let child: NodeID = Self.element("child", in: dom, parent: host)
        let shadow: NodeID = try #require(dom.attachShadow(to: host, mode: .open))
        let inner: NodeID = Self.element("inner", in: dom, parent: shadow)
        for node: NodeID in [last, child, inner, host] { dom.setAnimations([Self.key: Self.animation()], of: node) }

        #expect(dom.animatedNodes == [host, inner, child, last])
    }

    @Test func anAnimationIsNotAChangeOfTheNode() {
        let dom: DOMTree = DOMTree()
        let box: NodeID = Self.element("a", in: dom)
        let before: UInt64 = dom.revision
        let change: UInt64 = dom.changeRevision(of: box)

        _ = dom.addAnimation(Self.animation(), key: Self.key, of: box)
        let value: AnimatedValue? = dom.advanceAnimation(Self.key, of: box, to: 1)
        dom.removeAnimation(Self.key, from: box)
        dom.setAnimations([Self.key: Self.animation()], of: box)

        #expect(value != nil)
        #expect(dom.animatedNodes == [box])
        #expect(dom.revision == before)
        #expect(dom.changeRevision(of: box) == change)
    }

    @Test func detachedAndFreedNodesAreNotListed() {
        let dom: DOMTree = DOMTree()
        let box: NodeID = Self.element("a", in: dom)
        dom.setAnimations([Self.key: Self.animation()], of: box)

        dom.remove(box, from: dom.root)
        #expect(dom.animatedNodes.isEmpty)
        dom.append(box, to: dom.root)
        #expect(dom.animatedNodes == [box])

        dom.remove(box, from: dom.root)
        #expect(dom.release(keeping: []) == [box])
        #expect(dom.side.index.animations.isEmpty)
        dom.setAnimations([Self.key: Self.animation()], of: box)
        #expect(dom.side.index.animations.isEmpty)
    }

    // MARK: - IDs

    @Test func anElementIsFoundByTheIDItHasNow() {
        let dom: DOMTree = DOMTree()
        let box: NodeID = Self.element("a", in: dom)
        #expect(dom.element(withID: "a", in: dom.root) == box)

        dom.setAttribute("id", "b", of: box)
        #expect(dom.element(withID: "a", in: dom.root) == nil)
        #expect(dom.element(withID: "b", in: dom.root) == box)

        dom.setAttribute("class", "b", of: box)
        dom.setAttributes(["id": "c"], of: box)
        #expect(dom.element(withID: "b", in: dom.root) == nil)
        #expect(dom.element(withID: "c", in: dom.root) == box)

        dom.setAttributeList(AttributeList(["id": "d"]), of: box)
        #expect(dom.element(withID: "d", in: dom.root) == box)

        dom.removeAttribute("id", of: box)
        #expect(dom.element(withID: "d", in: dom.root) == nil)
        #expect(dom.side.index.holders(of: "d").isEmpty)
    }

    // DOM §4.2.4: the first element in tree order wins.
    @Test func theFirstOfTwoElementsWithOneIDWins() {
        let dom: DOMTree = DOMTree()
        let late: NodeID = Self.element("a", in: dom)
        let early: NodeID = dom.createElement(tag: "p", attributes: ["id": "a"])
        dom.insert(early, before: late, in: dom.root)
        #expect(dom.element(withID: "a", in: dom.root) == early)

        dom.append(early, to: dom.root)
        #expect(dom.element(withID: "a", in: dom.root) == late)
        dom.removeAttribute("id", of: late)
        #expect(dom.element(withID: "a", in: dom.root) == early)
    }

    @Test func onlyTheSearchedTreeCounts() throws {
        let dom: DOMTree = DOMTree()
        let host: NodeID = Self.element("host", in: dom)
        let shadow: NodeID = try #require(dom.attachShadow(to: host, mode: .open))
        let inner: NodeID = Self.element("a", in: dom, parent: shadow)
        let loose: NodeID = dom.createElement(tag: "div", attributes: ["id": "loose"])
        let looseChild: NodeID = Self.element("a", in: dom, parent: loose)

        #expect(dom.element(withID: "a", in: dom.root) == nil)
        #expect(dom.element(withID: "a", in: shadow) == inner)
        #expect(dom.element(withID: "a", in: loose) == looseChild)
        #expect(dom.element(withID: "loose", in: loose) == nil)
        #expect(dom.element(withID: "loose", in: dom.root) == nil)
    }

    @Test func clonedAndFreedElementsAreTracked() throws {
        let dom: DOMTree = DOMTree()
        let box: NodeID = Self.element("a", in: dom)
        let copy: NodeID = try #require(dom.clone(box, isDeep: true))
        dom.remove(box, from: dom.root)
        dom.append(copy, to: dom.root)
        #expect(dom.element(withID: "a", in: dom.root) == copy)

        #expect(dom.release(keeping: []).contains(box))
        #expect(dom.side.index.holders(of: "a") == [copy])
        dom.setAttribute("id", "z", of: box)
        #expect(dom.side.index.holders(of: "z").isEmpty)
    }

    @Test func anEmptyIDFindsNothing() {
        let dom: DOMTree = DOMTree()
        _ = Self.element("", in: dom)
        #expect(dom.element(withID: "", in: dom.root) == nil)
    }

    // MARK: - Helpers

    private static func element(_ id: String, in dom: DOMTree, parent: NodeID? = nil) -> NodeID {
        let node: NodeID = dom.createElement(tag: "p", attributes: ["id": id])
        dom.append(node, to: parent ?? dom.root)
        return node
    }

    private static func animation() -> StyleAnimation {
        return linearAnimation(.opacity, from: .number(1), to: .number(0))
    }
}
