import Foundation
import Testing

@testable import Engine

@Suite struct AbsoluteAxisTests {
    private static let container: AxisSpan = AxisSpan(start: 100, length: 200)

    private func place(_ start: CGFloat?, _ size: CGFloat?, _ end: CGFloat?, outside: CGFloat = 20, content: CGFloat = 50) -> [CGFloat] {
        let axis: AbsoluteAxis = AbsoluteAxis(container: Self.container, start: start, end: end, staticStart: 130)
        let found: AxisSpan = axis.placed(AbsoluteAxisBox(size: size, limits: .none, outside: outside, margins: .across(.none)), fitting: { min(content, $0) })
        return [found.start, found.length]
    }

    // CSS 2.1 §10.3.7: the eight ways to set or leave out left, width and right.
    @Test(arguments: [
        (nil, nil, nil, [130, 50]), (10, nil, nil, [110, 50]), (nil, 60, nil, [130, 60]), (nil, nil, 10, [220, 50]),
        (10, 60, nil, [110, 60]), (nil, 60, 10, [210, 60]), (10, nil, 10, [110, 160]), (10, 60, 10, [110, 60]),
    ] as [(CGFloat?, CGFloat?, CGFloat?, [CGFloat])])
    func whatIsLeftOutFollowsFromTheRest(start: CGFloat?, size: CGFloat?, end: CGFloat?, expected: [CGFloat]) {
        #expect(place(start, size, end) == expected)
    }

    @Test(arguments: [
        (nil, nil, nil, [130, 150]), (30, nil, nil, [130, 150]), (nil, nil, 30, [100, 150]), (150, nil, 100, [250, 0]), (300, nil, nil, [400, 0]), (nil, nil, 300, [-20, 0]),
    ] as [(CGFloat?, CGFloat?, CGFloat?, [CGFloat])])
    func thereIsLittleRoom(start: CGFloat?, size: CGFloat?, end: CGFloat?, expected: [CGFloat]) {
        #expect(place(start, size, end, content: 1000) == expected)
    }

    @Test(arguments: [
        (-10, nil, -10, [90, 200]), (-9999, 60, nil, [-9899, 60]), (nil, 60, -30, [250, 60]), (0, 0, 0, [100, 0]), (0, nil, 0, [100, 180]),
    ] as [(CGFloat?, CGFloat?, CGFloat?, [CGFloat])])
    func edgesCanBeNegativeOrZero(start: CGFloat?, size: CGFloat?, end: CGFloat?, expected: [CGFloat]) {
        #expect(place(start, size, end) == expected)
    }
}
