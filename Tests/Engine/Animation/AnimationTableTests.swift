import Testing

@testable import Engine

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

    @Test func aNodeGoesAwayWithItsLastAnimation() {
        var table: AnimationTable = AnimationTable()
        table.set([Self.fade: Self.animation(), Self.grow: Self.animation()], of: Self.node)

        let removed: (any Animation)? = table.remove(Self.fade, from: Self.node)
        #expect(removed != nil)
        #expect(table.nodes == [Self.node])

        _ = table.remove(Self.grow, from: Self.node)
        #expect(table.isEmpty)
    }

    @Test func removingWhatIsNotThereChangesNothing() {
        var table: AnimationTable = AnimationTable()
        let unknownNode: (any Animation)? = table.remove(Self.fade, from: Self.node)
        _ = table.add(Self.animation(), key: Self.fade, to: Self.node)
        let unknownKey: (any Animation)? = table.remove(Self.grow, from: Self.node)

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

    private static func animation() -> any Animation {
        return NumericAnimation(animatedProperty: .opacity, oldValue: 1, newValue: 0, timing: FrameTiming(totalFrames: 9, easing: .linear))
    }
}
