import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct GridTracksTests {
    private func fixed(_ px: CGFloat) -> TrackSize { return TrackSize(.length(.px(px))) }
    private func flexible(_ factor: CGFloat) -> TrackSize { return TrackSize(.fraction(factor)) }
    private func range(_ minimum: TrackSize.Breadth, _ maximum: TrackSize.Breadth) -> TrackSize { return TrackSize(minimum: minimum, maximum: maximum) }

    private func item(_ tracks: Range<Int>, _ smallest: CGFloat, _ largest: CGFloat, edges: CGFloat = 0, _ minimum: GridTrackItem.Minimum = .content) -> GridTrackItem {
        return GridTrackItem(tracks: tracks, widths: IntrinsicWidths(minContent: smallest, maxContent: largest), edges: edges, minimum: minimum)
    }

    private func sizes(_ tracks: [TrackSize], _ items: [GridTrackItem], _ space: GridSpace, gap: CGFloat = 0) -> [CGFloat] {
        return GridTrackSizer.size(tracks, items: items, space: space, gap: gap).sizes.map({ ($0 * 1000).rounded() / 1000 })
    }

    private func sizes(_ tracks: [TrackSize], _ space: GridSpace, gap: CGFloat = 0) -> [CGFloat] {
        return sizes(tracks, [], space, gap: gap)
    }

    // MARK: - Fixed and flexible

    // CSS Grid 1 §11.7
    @Test func theFlexibleTracksShareWhatIsLeft() {
        #expect(sizes([fixed(30), flexible(1), flexible(2)], .definite(340), gap: 5) == [30, 100, 200])
        #expect(sizes([flexible(1), flexible(1)], .definite(100)) == [50, 50])
        #expect(sizes([flexible(0), flexible(1)], .definite(100)) == [0, 100])
    }

    // CSS Grid 1 §7.2.4: factors below 1 in total leave a part of the space empty.
    @Test func factorsBelowOneLeaveSpace() {
        #expect(sizes([flexible(0.25), flexible(0.25)], .definite(100)) == [25, 25])
    }

    @Test func aFlexibleTrackIsNotSmallerThanItsContent() {
        #expect(sizes([flexible(1), flexible(1)], [item(0..<1, 80, 90)], .definite(100)) == [80, 20])
        #expect(sizes([flexible(1), flexible(1), flexible(1)], [item(0..<1, 80, 90), item(1..<2, 30, 30)], .definite(120)) == [80, 30, 10])
        #expect(sizes([range(.length(.px(0)), .fraction(1)), flexible(1)], [item(0..<1, 80, 90)], .definite(100)) == [50, 50])
    }

    @Test func tooLittleSpaceOverflows() {
        #expect(sizes([fixed(80), fixed(80)], .definite(100), gap: 10) == [80, 80])
        #expect(sizes([fixed(120), flexible(1)], .definite(100)) == [120, 0])
        #expect(sizes([.auto, .auto], [item(0..<1, 70, 200), item(1..<2, 60, 90)], .definite(100)) == [70, 60])
        #expect(sizes([.auto], [item(0..<1, 10, 20)], .definite(0)) == [10])
    }

    // MARK: - Content

    // CSS Grid 1 §11.6 and §11.8
    @Test func automaticTracksGrowToTheirContentAndShareTheRest() {
        #expect(sizes([.auto, .auto], [item(0..<1, 10, 40), item(1..<2, 10, 60)], .definite(100)) == [40, 60])
        #expect(sizes([.auto, .auto], [item(0..<1, 10, 40), item(1..<2, 10, 60)], .definite(200)) == [90, 110])
        #expect(sizes([.auto, .auto], [item(0..<1, 10, 100), item(1..<2, 10, 20)], .definite(60)) == [40, 20])
        #expect(sizes([fixed(30), .auto], [item(1..<2, 10, 60)], .definite(300), gap: 6) == [30, 264])
        #expect(sizes([.auto, flexible(1)], [item(0..<1, 10, 40)], .definite(100)) == [40, 60])
    }

    @Test func contentKeywordsStayAtTheirContent() {
        #expect(sizes([TrackSize(.minContent), TrackSize(.maxContent)], [item(0..<1, 10, 40), item(1..<2, 15, 60)], .definite(500)) == [10, 60])
        #expect(sizes([TrackSize(.maxContent)], [item(0..<1, 15, 60)], .definite(20)) == [60])
    }

    @Test func aSizeRangeStaysInside() {
        #expect(sizes([range(.length(.px(50)), .length(.px(100)))], .definite(70)) == [70])
        #expect(sizes([range(.length(.px(50)), .length(.px(100)))], .definite(500)) == [100])
        #expect(sizes([range(.length(.px(50)), .length(.px(20)))], .definite(500)) == [50])
        #expect(sizes([range(.length(.px(100)), .fraction(1)), range(.length(.px(100)), .fraction(1))], .definite(150)) == [100, 100])
    }

    // CSS Grid 1 §6.6
    @Test func theSmallestSizeOfAnItem() {
        #expect(sizes([flexible(1), flexible(1)], [item(0..<1, 80, 90, edges: 6, .none)], .definite(100)) == [50, 50])
        #expect(sizes([flexible(1), flexible(1)], [item(0..<1, 80, 80, edges: 6, .size)], .definite(100)) == [80, 20])
        #expect(sizes([range(.auto, .length(.px(30)))], [item(0..<1, 80, 90)], .definite(100)) == [30])
        #expect(sizes([range(.auto, .length(.px(30)))], [item(0..<1, 80, 80, .size)], .definite(100)) == [80])
    }

    // MARK: - Spanning

    // CSS Grid 1 §11.5
    @Test func aSpanningItemGrowsItsTracks() {
        #expect(sizes([.auto, .auto], [item(0..<2, 100, 100)], .maxContent) == [50, 50])
        #expect(sizes([.auto, .auto], [item(0..<2, 100, 100)], .maxContent, gap: 20) == [40, 40])
        #expect(sizes([fixed(30), .auto], [item(0..<2, 100, 100)], .maxContent) == [30, 70])
        #expect(sizes([.auto, .auto], [item(0..<1, 10, 10), item(0..<2, 30, 100)], .maxContent) == [10, 90])
        #expect(sizes([fixed(30), fixed(30)], [item(0..<2, 100, 100)], .maxContent) == [30, 30])
        #expect(sizes([.auto, .auto], [item(0..<2, 40, 40), item(0..<1, 30, 30), item(1..<2, 30, 30)], .maxContent) == [30, 30])
    }

    @Test func anItemOverFlexibleTracksDoesNotPushThem() {
        #expect(sizes([flexible(1), flexible(3)], [item(0..<2, 300, 400)], .definite(100)) == [25, 75])
        #expect(sizes([flexible(1), flexible(3)], [item(0..<2, 200, 200, .size)], .definite(100)) == [50, 150])
    }

    // MARK: - Without a width

    // CSS Grid 1 §5.2
    @Test func aGridIsMeasuredBetweenItsSmallestAndLargestWidth() {
        let tracks: [TrackSize] = [.auto, flexible(1), flexible(2)]
        let items: [GridTrackItem] = [item(0..<1, 10, 40), item(1..<2, 5, 20), item(2..<3, 5, 100)]
        #expect(sizes(tracks, items, .maxContent) == [40, 50, 100])
        #expect(sizes(tracks, items, .minContent) == [10, 5, 5])
        #expect(sizes([.auto], [item(0..<1, 30, 50, .none)], .minContent) == [30])
    }

    // MARK: - Limits

    @Test func noTracks() {
        let tracks: GridTracks = GridTrackSizer.size([], items: [], space: .definite(100), gap: 10)
        #expect(tracks.total == 0)
        #expect(tracks.stretched(to: 50) == tracks)
    }

    @Test func manyTracks() {
        let count: Int = GridStyle.trackLimit
        let items: [GridTrackItem] = (0..<count).map({ item($0..<($0 + 1), 1, 2) }) + [item(0..<count, 5, 5)]
        let tracks: GridTracks = GridTrackSizer.size(Array(repeating: .auto, count: count), items: items, space: .maxContent, gap: 1)
        #expect(tracks.total == CGFloat(count * 3 - 1))
    }

    @Test func positions() {
        let tracks: GridTracks = GridTracks(sizes: [10, 20, 30], gap: 5)
        #expect(tracks.total == 70)
        #expect(tracks.start(of: 1..<3) == 15)
        #expect(tracks.length(of: 1..<3) == 55)
        #expect(tracks.stretched(to: 100).sizes == [20, 30, 40])
        #expect(tracks.stretched(to: 10) == tracks)
    }
}
