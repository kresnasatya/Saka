import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
struct DeepNestingStyleTests {
    @Test func stylingFinishesAShallowPage() async {
        await #expect(processExitsWith: .success) { try await Self.style(depth: 5) }
    }

    @Test func stylingFinishesADeepPage() async {
        await #expect(processExitsWith: .success) { try await Self.style(depth: 1000) }
    }

    @Test func hasSelectorFinishesADeepPage() async {
        await #expect(processExitsWith: .success) { try await Self.matchHas(depth: 3000) }
    }

    @Test func automaticDirectionFinishesADeepPage() async {
        await #expect(processExitsWith: .success) { await Self.resolveDirection(depth: 3000) }
    }

    @MainActor
    @Test func snapshotOrderPutsTheShadowTreeBeforeTheChildren() throws {
        let page: DOMBuilder = DOMBuilder()
        let host: NodeID = page.element("div")
        let light: NodeID = page.element("p", in: host)
        let lightText: NodeID = page.text("light", in: light)
        let last: NodeID = page.element("b", in: host)
        let shadow: NodeID = try #require(page.dom.attachShadow(to: host, mode: .open))
        let inner: NodeID = page.element("p", in: shadow)

        let snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)
        var order: [Int] = []
        snapshot.preorder(from: try #require(snapshot.index(of: host)), into: &order)
        #expect(order.map({ snapshot.node($0).identity.id }) == [host, shadow, inner, light, lightText, last])
    }

    @MainActor
    @Test func automaticDirectionSkipsWholeSubtreesAndKeepsTheirOrder() throws {
        let page: DOMBuilder = DOMBuilder()
        let root: NodeID = page.element("div", ["dir": "auto"])
        let isolated: NodeID = page.element("p", ["dir": "ltr"], in: root)
        page.text("latin", in: page.element("b", in: isolated))
        page.text("latin", in: page.element("script", in: root))
        page.text("123", in: page.element("p", in: root))
        page.text("\u{05D0}", in: page.element("b", in: page.element("p", in: root)))
        page.text("latin", in: page.element("p", in: root))
        #expect(Self.direction(of: root, in: page) == .rtl)
    }

    // MARK: - Helpers

    @MainActor
    private static func style(depth: Int) throws {
        let page: DOMBuilder = DOMBuilder()
        let root: NodeID = page.element("html")
        let outer: NodeID = page.element("div", ["class": "outer"], in: root)
        let inside: NodeID = page.element("p")
        let text: NodeID = page.text("inside", in: inside)
        page.dom.append(page.wrap(inside, in: "div", times: depth)[0], to: outer)
        let after: NodeID = page.element("p", in: root)
        StyleInvalidation.markDocument(page.dom.ref(root))
        page.dom[marks: root].markDirtyDescendants()

        let rules: [RuleIndex.Rule] = CSSParser(
            "html { color: blue; } .outer { color: green; } p { background-color: yellow; } .outer p { background-color: red; }"
        ).parse().rules
        let cascade: StyleCascade = StyleCascade(
            rules: TreeRules(document: RuleIndex(rules: CascadeOrder.sorted(rules)), userAgent: RuleIndex(rules: []), shadows: [:]),
            media: MediaFeatures(
                preferences: ColorPreferences(prefersDark: false, usesForcedColors: false),
                viewport: Size(width: 800, height: 600),
                resolution: 1
            ),
            scope: nil
        )
        var snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)
        snapshot.root = root.index
        var pass: StylePass = StylePass(page.dom.styleInput(snapshot: snapshot, cascade: cascade))
        withStackUsed(mostOfTheStack, { pass.run() })
        let keys: AncestorSelectorKeys = pass.progress.ancestorKeys
        let applied: [NodeID] = pass.progress.applied.nodes
        page.dom.install(pass.finish())

        let insideStyle: ComputedStyle = page.dom.ref(inside).style.computed
        let afterStyle: ComputedStyle = page.dom.ref(after).style.computed
        #expect(insideStyle.text.color == BrowserColor(cssName: "green"))
        #expect(page.dom.ref(text).style.computed.text.color == BrowserColor(cssName: "green"))
        #expect(afterStyle.text.color == BrowserColor(cssName: "blue"))
        #expect(insideStyle.visual.background.color == BrowserColor(cssName: "red"))
        #expect(afterStyle.visual.background.color == BrowserColor(cssName: "yellow"))
        #expect(!keys.contains(.tag("html")))
        #expect(!keys.contains(.className("outer")))
        #expect(applied == flatOrder(page, from: root))
        #expect(applied.allSatisfy({ !page.dom[marks: $0].isDirty && !page.dom[marks: $0].hasDirtyDescendant }))
    }

    @MainActor
    private static func flatOrder(_ page: DOMBuilder, from root: NodeID) -> [NodeID] {
        var order: [NodeID] = []
        var pending: [NodeID] = [root]
        while let id: NodeID = pending.popLast() {
            order.append(id)
            pending.append(contentsOf: page.dom.flatChildren(of: id).reversed())
        }
        return order
    }

    @MainActor
    private static func matchHas(depth: Int) throws {
        let page: DOMBuilder = DOMBuilder()
        let root: NodeID = page.wrap(page.element("b"), in: "div", times: depth)[0]
        let snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)
        let start: Int = try #require(snapshot.index(of: root))
        var order: [Int] = []
        withStackUsed(mostOfTheStack, { snapshot.preorder(from: start, into: &order) })
        #expect(order.map({ snapshot.node($0).identity.id }) == flatOrder(page, from: root))
    }

    @MainActor
    private static func resolveDirection(depth: Int) {
        let page: DOMBuilder = DOMBuilder()
        let root: NodeID = page.element("div", ["dir": "auto"])
        let innermost: NodeID = page.element("b")
        page.text("\u{05D0}", in: innermost)
        page.dom.append(page.wrap(innermost, in: "b", times: depth)[0], to: root)
        var found: TextDirection? = nil
        withStackUsed(mostOfTheStack, { found = direction(of: root, in: page) })
        #expect(found == .rtl)
    }

    @MainActor
    private static func direction(of id: NodeID, in page: DOMBuilder) -> TextDirection? {
        let snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)
        return snapshot.index(of: id).flatMap({ TextDirectionResolver.resolve(snapshot, $0) })
    }
}
