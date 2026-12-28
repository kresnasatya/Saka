import Testing

@testable import Engine
@testable import TestSupport

// CSS 2.1 §9.7
@Suite(.serialized)
@MainActor
struct AbsoluteDisplayTests {
    nonisolated private static let displays: [String] = [
        "inherit", "initial", "unset", "revert", "inline", "inline-block", "inline-flex", "inline-table", "table-cell", "table-row", "table-caption", "-webkit-box", "run-in", "nonsense", "contents", "block", "grid", "flex", "none",
    ]

    @Test(arguments: displays, ["block", "inline", "inline-block", "none", "grid"])
    func everyBoxIsLaidOutAndPainted(display: String, parent: String) {
        for position: String in ["absolute", "fixed", "relative; float: left"] {
            for html: String in ["<a>before</a><div id=x><b>inside</b></div>", "<div id=x><b>inside</b></div>after", "<p>one</p><div id=x>inside</div><p>two</p>"] {
                let page: LayoutTestPage = LayoutTestPage(
                    html: "<html><body><div id=p>\(html)</div></body></html>",
                    rules: "html, body, div, p { display: block; } #p { display: \(parent); } #x { display: \(display); position: \(position); top: 0; }"
                )
                page.frame.setNeedsPaint()
                page.frame.paint()
                #expect(!treeToList(page.tree, page.tree.rootID).contains(where: { page.tree.isDirty(.zoom, at: $0) }), "\(position) \(html)")
            }
        }
    }
}
