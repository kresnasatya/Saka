import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct RenderPassesTests {
    @Test func aPassFinishesOnce() {
        var layout: RenderPasses = RenderPasses()
        #expect(layout.pass == nil)
        let slot: RenderSlot = layout.start(Self.key(400), note: Self.note(holdsPaint: true))
        #expect(layout.pass?.slot === slot)

        let finished: RenderPasses.Pass? = layout.finish(slot)

        #expect(finished?.key == Self.key(400))
        #expect(finished?.note.holdsPaint == true)
        #expect(layout.pass == nil)
        #expect(layout.finish(slot) == nil)
    }

    @Test func anAbandonedPassDoesNotFinish() {
        var layout: RenderPasses = RenderPasses()
        let slot: RenderSlot = layout.start(Self.key(400), note: Self.note(holdsPaint: false))
        layout.abandon()
        #expect(layout.pass == nil)
        #expect(layout.finish(slot) == nil)
    }

    @Test func anOldSlotDoesNotFinishANewerPass() {
        var layout: RenderPasses = RenderPasses()
        let old: RenderSlot = layout.start(Self.key(400), note: Self.note(holdsPaint: false))
        layout.abandon()
        let new: RenderSlot = layout.start(Self.key(300), note: Self.note(holdsPaint: false))

        #expect(layout.finish(old) == nil)
        #expect(layout.pass?.slot === new)
        #expect(layout.finish(new)?.key == Self.key(300))
    }

    @Test func aChangeIsRememberedOnlyWhileAPassRuns() {
        var layout: RenderPasses = RenderPasses()
        layout.note(.content)
        let first: RenderSlot = layout.start(Self.key(400), note: Self.note(holdsPaint: false))
        #expect(layout.pass?.change == LayoutChange.none)
        layout.note(.content)
        #expect(layout.finish(first)?.change == .content)

        layout.note(.content)
        let second: RenderSlot = layout.start(Self.key(400), note: Self.note(holdsPaint: false))
        #expect(layout.finish(second)?.change == LayoutChange.none)
    }

    @Test func theLargestChangeCounts() {
        var layout: RenderPasses = RenderPasses()
        let slot: RenderSlot = layout.start(Self.key(400), note: Self.note(holdsPaint: false))
        layout.note(.animation)
        #expect(layout.pass?.change == .animation)
        layout.note(.content)
        layout.note(.animation)
        #expect(layout.finish(slot)?.change == .content)
    }

    private static func note(holdsPaint: Bool) -> RenderNote {
        return RenderNote(holdsPaint: holdsPaint, flipped: 0, viewportStyle: false, time: 0)
    }

    private static func key(_ width: CGFloat) -> LayoutJobKey {
        return LayoutJobKey(size: Size(width: width, height: 600), zoom: 1, targetsRevision: 0)
    }
}
