import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LayoutGrowthTests {
    @Test func aPageThatKeepsReplacingItsBoxesDoesNotGrow() {
        let page: SlotReusePage = SlotReusePage()
        for round: Int in 0..<10 { page.replaceRows(round) }
        let settled: Int = page.tree.slotCount
        for round: Int in 10..<60 { page.replaceRows(round) }
        #expect(page.tree.slotCount <= settled * 3 / 2)
        #expect(page.tree.textRuns.count <= page.tree.liveIDs.count)
        page.expectNoStaleIDs("after 60 rounds")
        expectIncrementalMatchesFull(page.page)
    }

    @Test func aTableIsLaidOutQuickly() {
        let row: String = "<tr>" + String(repeating: "<td>word", count: 10)
        let time: Duration = ContinuousClock().measure({
            let page: LayoutTestPage = LayoutTestPage(html: "<!DOCTYPE html><html><body><table>" + String(repeating: row, count: 200) + "</table></body></html>", rules: "")
            page.frame.setStyleRules(defaultStyleSheet)
            page.frame.setNeedsRender()
            page.frame.render()
        })
        #expect(time < .seconds(20))
    }
}
