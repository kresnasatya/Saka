import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NoscriptAccessibilityTests {
    @Test func aNoscriptIsNotReadAloud() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>shown</p><noscript><p>Enable JavaScript</p></noscript>", rules: "")
        let root: AccessibilityNode = AccessibilityNode(node: page.frame.nodes)
        root.build()
        #expect(treeToList(root).map({ $0.text }).filter({ !$0.isEmpty }) == ["shown"])
    }
}
