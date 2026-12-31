import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct HiddenContentAccessibilityTests {
    // CSS Display 3 §2.5
    @Test func contentWithoutABoxIsNotReadAloud() {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<p>shown</p><p class="h">gone <b>too</b></p><button class="h" aria-label="no"></button><div class="c"><p>inside</p></div>"#,
            rules: "p, div { display: block; } .h { display: none; } .c { display: contents; }"
        )
        #expect(Self.texts(of: page) == ["shown", "inside"])
    }

    private static func texts(of page: LayoutTestPage) -> [String] {
        let root: AccessibilityNode = AccessibilityNode(node: page.frame.nodes)
        root.build()
        return treeToList(root).map(\.text).filter({ !$0.isEmpty })
    }
}
