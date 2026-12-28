import Foundation
import Testing

@testable import Engine

@Suite struct FlexLineSizerTests {
    private func item(_ base: CGFloat, _ grow: CGFloat = 0, _ shrink: CGFloat = 1, min: CGFloat = 0, max: CGFloat = .infinity, outside: CGFloat = 0) -> FlexLineItem {
        return FlexLineItem(base: base, limits: SizeLimits(minimum: min, maximum: max), outside: outside, factors: FlexStyle.Flexibility(grow: grow, shrink: shrink, basis: .auto))
    }

    private func widths(_ items: [FlexLineItem], _ space: CGFloat, gap: CGFloat = 0) -> [CGFloat] {
        return FlexLineSizer.widths(of: items, in: space, gap: gap).map({ ($0 * 1000).rounded() / 1000 })
    }

    // MARK: - Growing

    @Test func theFactorsShareTheFreeSpace() {
        #expect(widths([item(10), item(10)], 100) == [10, 10])
        #expect(widths([item(10, 1), item(10)], 100) == [90, 10])
        #expect(widths([item(0, 1), item(0, 3)], 100) == [25, 75])
        #expect(widths([item(10, 1), item(30, 1)], 100) == [40, 60])
        #expect(widths([item(0, 1, outside: 10), item(0, 1)], 100, gap: 10) == [40, 40])
    }

    // CSS Flexbox 1 §9.7: a sum below 1 leaves space.
    @Test func factorsBelowOneLeaveSpace() {
        #expect(widths([item(0, 0.25), item(0, 0.25)], 100) == [25, 25])
        #expect(widths([item(0, 0.5, max: 10), item(0, 0.3)], 100) == [10, 30])
        #expect(widths([item(100, 0, 0.25), item(100, 0, 0.25)], 100) == [75, 75])
    }

    @Test func aFullItemLeavesTheRestToTheOthers() {
        #expect(widths([item(0, 1, max: 20), item(0, 1), item(0, 1)], 100) == [20, 40, 40])
        #expect(widths([item(0, 1, max: 20), item(0, 1, max: 30), item(0, 1)], 120) == [20, 30, 70])
        #expect(widths([item(0, 1, min: 80), item(0, 1), item(0, 1)], 100) == [80, 10, 10])
        #expect(widths([item(0, 1, max: 20), item(0, 1, min: 70), item(0, 1)], 100) == [15, 70, 15])
        #expect(widths([item(50, 1, max: 20), item(0, 1)], 100) == [20, 80])
        #expect(widths([item(0, 1, max: 10), item(0, 1, max: 10)], 100) == [10, 10])
    }

    // MARK: - Shrinking

    // CSS Flexbox 1 §9.7: the factor counts times the base size.
    @Test func largerItemsShrinkMore() {
        #expect(widths([item(100), item(300)], 200) == [50, 150])
        #expect(widths([item(100, 0, 3), item(300)], 200) == [0, 200])
        #expect(widths([item(100, 0, 0), item(300)], 200) == [100, 100])
        #expect(widths([item(100, 0, 0), item(300, 0, 0)], 200) == [100, 300])
    }

    @Test func aSmallestSizeStopsTheShrinking() {
        #expect(widths([item(100, min: 80), item(100)], 100) == [80, 20])
        #expect(widths([item(100, min: 80), item(100, min: 90)], 100) == [80, 90])
        #expect(widths([item(100, min: 200), item(100)], 150) == [200, 0])
        #expect(widths([item(100, min: 60), item(100, min: 40), item(100)], 120) == [60, 40, 20])
        #expect(widths([item(100, outside: 30), item(100)], 100, gap: 10) == [30, 30])
    }

    // MARK: - Limits

    @Test func littleOrNothing() {
        #expect(widths([], 100).isEmpty)
        #expect(widths([item(0, 1)], 0) == [0])
        #expect(widths([item(0), item(0)], -50) == [0, 0])
        #expect(widths([item(50), item(50)], 0) == [0, 0])
        #expect(widths([item(50, 1), item(50, 1)], 100) == [50, 50])
        #expect(widths([item(0, 0, 1, outside: 20)], 10) == [0])
    }

    @Test func enormousFactorsStayFinite() {
        #expect(widths([item(0, 1e308), item(0, 1e308)], 100) == [50, 50])
        #expect(widths([item(100, 0, 1e308), item(100, 0, 1e308)], 100) == [50, 50])
        #expect(widths([item(0, 1e-300)], 100) == [0])
    }

    @Test func manyItems() {
        let items: [FlexLineItem] = (0..<2000).map({ item(0, 1, max: CGFloat($0)) })
        let found: [CGFloat] = widths(items, 500_000)
        #expect(abs(found.reduce(0, +) - 500_000) < 1)
        #expect(found[10] == 10)
        #expect(found[1999] == found[1998])
    }
}
