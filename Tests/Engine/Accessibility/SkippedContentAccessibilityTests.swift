import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct SkippedContentAccessibilityTests {
    // CSS Containment 2 §4
    @Test func skippedContentsAreNotReadAloud() {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<p>shown</p><div class=h><p>skipped</p><button>no</button></div><div class=h tabindex=0 aria-label=box>skipped</div>", rules: "p, div { display: block; } .h { content-visibility: hidden; }"
        )
        let root: AccessibilityNode = AccessibilityNode(node: page.frame.nodes)
        root.build()
        #expect(treeToList(root).map({ $0.text }).filter({ !$0.isEmpty }) == ["shown", "box"])
    }
}
