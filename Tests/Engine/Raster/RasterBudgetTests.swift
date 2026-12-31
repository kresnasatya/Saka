import Foundation
import Testing

@testable import Engine

@Suite
struct RasterBudgetTests {
    private static let bounds: Rect = Rect(left: 0, top: 0, right: 1024, bottom: 1024)

    private func plannedTiles(_ budget: inout RasterBudget) -> Int {
        var layer: RasterLayer = RasterLayer(displayItem: .rect(rect: Self.bounds, color: BrowserColor(cssName: "black")))
        let strips: [TileStrip] = layer.rasterIfNeeded(
            index: 0,
            grid: TileGrid(scale: ContentScale(display: 1)),
            store: TileStore(tileSize: RasterLayer.tileSize),
            region: RasterRegion(hint: Self.bounds, visible: Self.bounds),
            budget: &budget
        )
        return strips.reduce(0, { $0 + $1.tiles.count })
    }

    @Test func layersSpendFromTheSameBudget() {
        var plenty: RasterBudget = RasterBudget(10_000)
        let whole: Int = plannedTiles(&plenty)
        #expect(whole > 1)
        #expect(plenty.remaining == 10_000 - UInt(whole))

        var budget: RasterBudget = RasterBudget(UInt(whole) + 1)
        #expect(plannedTiles(&budget) == whole)
        #expect(plannedTiles(&budget) == 1)
        #expect(budget.remaining == 0)
    }

    @Test func aSpentBudgetPlansNothing() {
        var budget: RasterBudget = RasterBudget(0)
        #expect(plannedTiles(&budget) == 0)
        #expect(budget.remaining == 0)
    }
}
