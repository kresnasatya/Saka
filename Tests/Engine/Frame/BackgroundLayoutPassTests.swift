import Foundation
import Testing

@testable import Engine

@Suite struct BackgroundLayoutPassTests {
    @Test func aPassFinishesOnce() {
        var layout: BackgroundLayout = BackgroundLayout()
        #expect(layout.pass == nil)
        let slot: LayoutSlot = layout.start(Self.key(400), holdsPaint: true)
        #expect(layout.pass?.slot === slot)

        let finished: BackgroundLayout.Pass? = layout.finish(slot)

        #expect(finished?.key == Self.key(400))
        #expect(finished?.holdsPaint == true)
        #expect(layout.pass == nil)
        #expect(layout.finish(slot) == nil)
    }

    @Test func anAbandonedPassDoesNotFinish() {
        var layout: BackgroundLayout = BackgroundLayout()
        let slot: LayoutSlot = layout.start(Self.key(400), holdsPaint: false)
        layout.abandon()
        #expect(layout.pass == nil)
        #expect(layout.finish(slot) == nil)
    }

    @Test func anOldSlotDoesNotFinishANewerPass() {
        var layout: BackgroundLayout = BackgroundLayout()
        let old: LayoutSlot = layout.start(Self.key(400), holdsPaint: false)
        layout.abandon()
        let new: LayoutSlot = layout.start(Self.key(300), holdsPaint: false)

        #expect(layout.finish(old) == nil)
        #expect(layout.pass?.slot === new)
        #expect(layout.finish(new)?.key == Self.key(300))
    }

    @Test func aChangeIsRememberedOnlyWhileAPassRuns() {
        var layout: BackgroundLayout = BackgroundLayout()
        layout.note(.content)
        let first: LayoutSlot = layout.start(Self.key(400), holdsPaint: false)
        #expect(layout.pass?.change == LayoutChange.none)
        layout.note(.content)
        #expect(layout.finish(first)?.change == .content)

        layout.note(.content)
        let second: LayoutSlot = layout.start(Self.key(400), holdsPaint: false)
        #expect(layout.finish(second)?.change == LayoutChange.none)
    }

    @Test func theLargestChangeCounts() {
        var layout: BackgroundLayout = BackgroundLayout()
        let slot: LayoutSlot = layout.start(Self.key(400), holdsPaint: false)
        layout.note(.animation)
        #expect(layout.pass?.change == .animation)
        layout.note(.content)
        layout.note(.animation)
        #expect(layout.finish(slot)?.change == .content)
    }

    private static func key(_ width: CGFloat) -> LayoutJobKey {
        return LayoutJobKey(size: Size(width: width, height: 600), zoom: 1, targetsRevision: 0)
    }
}
