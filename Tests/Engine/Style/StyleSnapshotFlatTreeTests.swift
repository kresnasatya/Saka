import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleSnapshotFlatTreeTests {
    private func shadowPage() throws -> (page: DOMBuilder, host: NodeID, inner: NodeID) {
        let page: DOMBuilder = DOMBuilder()
        let host: NodeID = page.element("div")
        page.text("light", in: page.element("p", in: host))
        page.element("b", in: host)
        let shadow: NodeID = try #require(page.dom.attachShadow(to: host, mode: .open))
        let inner: NodeID = page.element("section", in: shadow)
        page.element("slot", in: inner)
        let nested: NodeID = page.element("aside", in: shadow)
        let nestedShadow: NodeID = try #require(page.dom.attachShadow(to: nested, mode: .closed))
        page.text("deep", in: page.element("i", in: nestedShadow))
        page.element("u", in: nested)
        return (page, host, inner)
    }

    private func expectSameFlatTree(_ snapshot: StyleSnapshot, _ dom: DOMTree) {
        dom.forEachNode({ (id: NodeID) -> Void in
            #expect(snapshot.flatChildren(of: id.index) == dom.flatChildren(of: id), "children of \(id.raw)")
            #expect(snapshot.flatParent(of: id.index) == dom.flatParent(of: id)?.index, "parent of \(id.raw)")
            #expect(snapshot.shadowRoot(of: id.index) == dom.shadowRoot(of: id), "shadow root of \(id.raw)")
        })
    }

    @Test func theSnapshotSeesTheFlatTreeTheDocumentSees() throws {
        let fixture: (page: DOMBuilder, host: NodeID, inner: NodeID) = try shadowPage()
        expectSameFlatTree(StyleSnapshotBuilder.build(dom: fixture.page.dom), fixture.page.dom)
    }

    @Test func aShadowRootShowsInPlaceOfTheChildrenOfItsHost() throws {
        let fixture: (page: DOMBuilder, host: NodeID, inner: NodeID) = try shadowPage()
        let snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: fixture.page.dom)
        let shown: [NodeID] = snapshot.flatChildren(of: fixture.host.index)
        #expect(shown.count == 2)
        #expect(shown.first == fixture.inner)
        #expect(snapshot.flatParent(of: fixture.inner.index) == fixture.host.index)
    }

    @Test func anUpdatedSnapshotKeepsTheFlatTree() throws {
        let fixture: (page: DOMBuilder, host: NodeID, inner: NodeID) = try shadowPage()
        var snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: fixture.page.dom)
        let late: NodeID = fixture.page.element("div")
        fixture.page.element("em", in: late)
        _ = try #require(fixture.page.dom.attachShadow(to: late, mode: .open))
        StyleSnapshotBuilder.update(&snapshot, dom: fixture.page.dom)
        expectSameFlatTree(snapshot, fixture.page.dom)
    }

    @Test func aRelationChangeIsFoundInTheSnapshotAlone() throws {
        let page: DOMBuilder = DOMBuilder()
        let outer: NodeID = page.element("div", in: page.dom.root)
        let with: NodeID = page.element("p", in: outer)
        page.element("b", in: with)
        let without: NodeID = page.element("p", in: outer)
        let selector: [any CSSSelector] = try CSSParser("p:has(b)").selectorList()
        var snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)

        let changes: RelationChanges = RelationChanges(
            snapshot: &snapshot,
            shownValidity: nil,
            selectors: selector.flatMap({ $0.hasSelectors })
        )

        #expect(changes.satisfiedHas.map(\.id).contains(with))
        #expect(!changes.satisfiedHas.map(\.id).contains(without))
        #expect(page.dom.flags(of: with).satisfiedHas.isEmpty)
    }
}
