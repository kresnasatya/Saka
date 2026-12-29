import Foundation
import Testing

@testable import Engine

@Suite struct FlexLinesTests {
    private func ranges(_ lengths: [CGFloat], _ space: CGFloat, gap: CGFloat = 0) -> [Range<Int>] {
        return FlexLines.ranges(of: lengths, in: space, gap: gap)
    }

    // CSS Flexbox 1 §9.3
    @Test func itemsGoToTheNextLineWhenTheyDoNotFit() {
        #expect(ranges([], 100) == [])
        #expect(ranges([40, 40, 40], 100) == [0..<2, 2..<3])
        #expect(ranges([50, 50, 50], 100) == [0..<2, 2..<3])
        #expect(ranges([50, 50], 100, gap: 1) == [0..<1, 1..<2])
        #expect(ranges([45, 45, 45], 100, gap: 10) == [0..<2, 2..<3])
        #expect(ranges([300, 10, 300, 10], 100) == [0..<1, 1..<2, 2..<3, 3..<4])
        #expect(ranges([0, 100, 0, 0], 100) == [0..<4])
        #expect(ranges([10, 10], 0) == [0..<1, 1..<2])
        #expect(ranges([10, 10], .infinity) == [0..<2])
    }

    @Test func thirdsStayInOneLine() {
        let third: CGFloat = 100 / 3 + 0.000_000_1
        #expect(ranges([third, third, third], 100) == [0..<3])
    }
}
