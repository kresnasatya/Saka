import Foundation
import Testing

@testable import Engine

@Suite struct TileGridTests {
    private static let pageZooms: [CGFloat] = [1, 1.1]

    @Test(arguments: pageZooms)
    func tileAwayFromTheOriginKeepsItsPlaceAndSize(page: CGFloat) {
        let grid: TileGrid = TileGrid(scale: ContentScale(display: 2, page: page))
        let side: CGFloat = 128 / page

        let frame: Rect = grid.frame(for: TileIndex(row: 2, col: 3))

        #expect(abs(frame.left - 3 * side) < 1e-9)
        #expect(abs(frame.top - 2 * side) < 1e-9)
        #expect(abs(frame.right - 4 * side) < 1e-9)
        #expect(abs(frame.bottom - 3 * side) < 1e-9)
    }

    @Test(arguments: pageZooms)
    func neighbouringTilesMeetWithoutAGap(page: CGFloat) {
        let grid: TileGrid = TileGrid(scale: ContentScale(display: 2, page: page))

        for index: Int in 0..<50 {
            let tile: Rect = grid.frame(for: TileIndex(row: index, col: index))
            let next: Rect = grid.frame(for: TileIndex(row: index + 1, col: index + 1))
            #expect(abs(tile.right - next.left) < 1e-9)
            #expect(abs(tile.bottom - next.top) < 1e-9)
        }
    }

    @Test func sliceOfAStripThatStartsPastTheOriginIsRelativeToThatStrip() {
        let grid: TileGrid = TileGrid(scale: ContentScale(display: 2, page: 1))
        let strip: Rect = Rect(left: 128, top: 256, right: 512, bottom: 384)
        let key: TileKey = TileKey(
            layer: LayerID(effect: nil, ordinal: 0), index: TileIndex(row: 2, col: 3), contentHash: 0, scale: TileScale(2)
        )

        let slice: Rect = TileStrip.sliceRect(for: key, in: strip, grid: grid)

        #expect(slice == Rect(left: 512, top: 0, right: 768, bottom: 256))
    }
}
