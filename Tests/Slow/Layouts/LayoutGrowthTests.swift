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
}
