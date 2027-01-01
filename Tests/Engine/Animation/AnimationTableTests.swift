import Testing

@testable import Engine
@testable import TestSupport

@Suite
struct AnimationTableTests {
    private static let node: NodeID = NodeID(raw: 3)
    private static let fade: AnimationKey = .property(.opacity)
    private static let grow: AnimationKey = .keyframes("grow", .opacity)

    @Test func onlyANewKeyCountsAsAdded() {
        var table: AnimationTable = AnimationTable()
        #expect(table.isEmpty)

        let first: Bool = table.add(Self.animation(), key: Self.fade, to: Self.node)
        let again: Bool = table.add(Self.animation(), key: Self.fade, to: Self.node)
        let other: Bool = table.add(Self.animation(), key: Self.grow, to: Self.node)

        #expect(first && !again && other)
        #expect(table[Self.node].count == 2)
        #expect(table.nodes == [Self.node])
    }

    @Test func advancingMovesOnlyTheAnimationOfThatKey() {
        var table: AnimationTable = AnimationTable()
        table.set([Self.fade: linearAnimation(.opacity, from: .number(1), to: .number(0), frames: 2), Self.grow: Self.animation()], of: Self.node)
        let before: StyleAnimation? = table[Self.node][Self.fade]

        var values: [AnimatedValue?] = []
        for frame: Int in 1...3 { values.append(table.advance(Self.fade, of: Self.node, to: Double(frame) * secondsPerFrame)) }
        let untouched: AnimatedValue? = table.advance(Self.grow, of: Self.node, to: secondsPerFrame)
        let unknown: AnimatedValue? = table.advance(Self.fade, of: NodeID(raw: 9), to: secondsPerFrame)

        #expect(values == [.number(0.5), .number(0), nil])
        #expect(untouched == .number(1 - 1.0 / 9))
        #expect(unknown == nil)
        #expect(table.nodes == [Self.node])
        var copy: StyleAnimation? = before
        let first: AnimatedValue? = copy?.advance(to: secondsPerFrame)
        #expect(first == .number(0.5))
    }

    @Test func aNodeGoesAwayWithItsLastAnimation() {
        var table: AnimationTable = AnimationTable()
        table.set([Self.fade: Self.animation(), Self.grow: Self.animation()], of: Self.node)

        let removed: StyleAnimation? = table.remove(Self.fade, from: Self.node)
        #expect(removed != nil)
        #expect(table.nodes == [Self.node])

        _ = table.remove(Self.grow, from: Self.node)
        #expect(table.isEmpty)
    }

    @Test func removingWhatIsNotThereChangesNothing() {
        var table: AnimationTable = AnimationTable()
        let unknownNode: StyleAnimation? = table.remove(Self.fade, from: Self.node)
        _ = table.add(Self.animation(), key: Self.fade, to: Self.node)
        let unknownKey: StyleAnimation? = table.remove(Self.grow, from: Self.node)

        #expect(unknownNode == nil && unknownKey == nil)
        #expect(table[Self.node].count == 1)
    }

    @Test func anEmptySetAndAFreedNodeLeaveNoEntry() {
        var table: AnimationTable = AnimationTable()
        let kept: NodeID = NodeID(raw: 4)
        table.set([Self.fade: Self.animation()], of: Self.node)
        table.set([Self.fade: Self.animation()], of: kept)

        table.forget([Self.node, NodeID(raw: 9)])
        #expect(table.nodes == [kept])

        table.set([:], of: kept)
        #expect(table.isEmpty)
    }

    private static func animation() -> StyleAnimation {
        return linearAnimation(.opacity, from: .number(1), to: .number(0), frames: 9)
    }
}
