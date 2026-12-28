import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
struct DeepNestingTraversalTests {
    @MainActor
    @Test func traversalsListEveryNodeInTreeOrder() throws {
        let page: DOMBuilder = DOMBuilder()
        let host: NodeID = page.element("div")
        let light: NodeID = page.element("p", in: host)
        let lightText: NodeID = page.text("light", in: light)
        let last: NodeID = page.element("b", in: host)
        let shadow: NodeID = try #require(page.dom.attachShadow(to: host, mode: .open))
        let inner: NodeID = page.element("p", in: shadow)
        let innerText: NodeID = page.text("inner", in: inner)

        let root: DOMRef = page.dom.ref(host)
        #expect(treeToList(root).map(\.id) == [host, light, lightText, last])
        #expect(flatTreeToList(root).map(\.id) == [host, inner, innerText])
        #expect(shadowIncludingTree(root).map(\.id) == [host, shadow, inner, innerText, light, lightText, last])
    }

    @Test func traversalsFinishADeepTree() async {
        await #expect(processExitsWith: .success) { await Self.listDeepTree() }
    }

    // MARK: - Helpers

    @MainActor
    private static func listDeepTree() {
        let page: DOMBuilder = DOMBuilder()
        let expected: [NodeID] = page.wrap(page.element("b"), in: "div", times: 5000)
        let root: NodeID = expected[0]
        for traversal: @MainActor (DOMRef) -> [DOMRef] in [treeToList, flatTreeToList, shadowIncludingTree] {
            var listed: [NodeID] = []
            withStackUsed(mostOfTheStack, { listed = traversal(page.dom.ref(root)).map(\.id) })
            #expect(listed == expected)
        }
    }
}
