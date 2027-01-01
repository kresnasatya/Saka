import Foundation
import Testing

@testable import Engine

@Suite struct BackgroundLayoutPassTests {
    @Test func aPassFinishesOnce() {
        var layout: BackgroundLayout = BackgroundLayout()
        #expect(layout.pass == nil)
        let slot: LayoutSlot = layout.start(Self.key(400), movesViewportOnly: true)
        #expect(layout.pass?.slot === slot)

        let finished: BackgroundLayout.Pass? = layout.finish(slot)

        #expect(finished?.key == Self.key(400))
        #expect(finished?.movesViewportOnly == true)
        #expect(layout.pass == nil)
        #expect(layout.finish(slot) == nil)
    }

    @Test func anAbandonedPassDoesNotFinish() {
        var layout: BackgroundLayout = BackgroundLayout()
        let slot: LayoutSlot = layout.start(Self.key(400), movesViewportOnly: false)
        layout.abandon()
        #expect(layout.pass == nil)
        #expect(layout.finish(slot) == nil)
    }

    @Test func anOldSlotDoesNotFinishANewerPass() {
        var layout: BackgroundLayout = BackgroundLayout()
        let old: LayoutSlot = layout.start(Self.key(400), movesViewportOnly: false)
        layout.abandon()
        let new: LayoutSlot = layout.start(Self.key(300), movesViewportOnly: false)

        #expect(layout.finish(old) == nil)
        #expect(layout.pass?.slot === new)
        #expect(layout.finish(new)?.key == Self.key(300))
    }

    @Test func aChangeIsRememberedOnlyWhileAPassRuns() {
        var layout: BackgroundLayout = BackgroundLayout()
        layout.noteChange()
        let first: LayoutSlot = layout.start(Self.key(400), movesViewportOnly: false)
        #expect(layout.pass?.isDirty == false)
        layout.noteChange()
        #expect(layout.finish(first)?.isDirty == true)

        layout.noteChange()
        let second: LayoutSlot = layout.start(Self.key(400), movesViewportOnly: false)
        #expect(layout.finish(second)?.isDirty == false)
    }

    private static func key(_ width: CGFloat) -> LayoutJobKey {
        return LayoutJobKey(size: Size(width: width, height: 600), zoom: 1, targetsRevision: 0)
    }
}
