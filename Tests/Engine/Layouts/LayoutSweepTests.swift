import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LayoutSweepTests {
    private static let rules: String = """
        body { display: block; font-size: 20px; }
        p { display: block; }
        div { display: block; }
        """

    @Test func sweepLooksOnlyAtWhatThePassDetached() throws {
        let short: String = (0..<40).map({ "<p>short \($0)</p>" }).joined()
        let page: LayoutTestPage = LayoutTestPage(
            html: """
                <p id="long">alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron</p>
                \(short)
                """,
            rules: Self.rules
        )
        let live: Int = page.tree.liveIDs.count

        page.frame.setViewport(width: 300, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        profiler.reset()
        page.frame.render()
        page.frame.setViewport(width: 800, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        profiler.reset()
        page.frame.render()

        let examined: Int = profiler.snapshot()["layout.sweep.examined"]?.count ?? 0
        #expect(examined > 0, "lines were detached but the sweep did not run")
        #expect(examined < live / 4, "the sweep looked at \(examined) of \(live) nodes")
        expectOnlyReachableNodesAreLive(page.tree)
        expectIncrementalMatchesFull(page)
    }

    @Test func noUnreachableNodeSurvivesAPass() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: """
                <div id="box"><p id="one">one two three four five six seven eight</p><p id="two">two</p></div>
                <div id="donor"><p>alpha beta gamma delta epsilon zeta eta theta</p><p>moved</p></div>
                <p id="tail">tail words that wrap when the viewport becomes narrow</p>
                """,
            rules: Self.rules
        )
        let moved: [NodeID] = page.frame.dom.children(of: page.node("donor")).reversed()
        let steps: [() -> Void] = [
            { page.frame.setViewport(width: 260, height: page.frame.frameHeight) },
            { page.frame.setViewport(width: 700, height: page.frame.frameHeight) },
            { #expect(page.frame.replaceChildren(of: page.node("box"), with: moved) == .done) },
            { page.frame.setViewport(width: 300, height: page.frame.frameHeight) },
            {
                page.apply(.add("p", ["id": "made"], into: "donor"))
                page.apply(.text("made with several words that wrap", in: "made"))
                page.apply(.text("short", in: "tail"))
            },
            { page.frame.setViewport(width: 220, height: page.frame.frameHeight) },
            { page.apply(.empty("box")) },
            { page.frame.setViewport(width: 640, height: page.frame.frameHeight) },
        ]
        for step in steps {
            step()
            page.frame.setNeedsViewportResize()
            page.frame.render()
            expectOnlyReachableNodesAreLive(page.tree)
        }
        expectIncrementalMatchesFull(page)
    }
}

@MainActor
private func expectOnlyReachableNodesAreLive(
    _ tree: LayoutTree,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let reachable: Set<LayoutID> = Set(treeToList(tree, tree.rootID))
    let live: Set<LayoutID> = Set(tree.liveIDs)
    #expect(
        live == reachable,
        "live but unreachable: \(live.subtracting(reachable).count), reachable but removed: \(reachable.subtracting(live).count)",
        sourceLocation: sourceLocation
    )
}
