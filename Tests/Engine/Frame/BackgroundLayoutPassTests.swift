import Foundation
import Testing

@testable import Engine

@Suite struct BackgroundLayoutPassTests {
    @Test func aPassFinishesOnce() {
        var layout: BackgroundLayout = BackgroundLayout()
        #expect(layout.pass == nil)
        let id: UInt = layout.start(Self.key(400), movesViewportOnly: true)
        #expect(layout.pass?.id == id)

        let finished: BackgroundLayout.Pass? = layout.finish(id)

        #expect(finished?.key == Self.key(400))
        #expect(finished?.movesViewportOnly == true)
        #expect(layout.pass == nil)
        #expect(layout.finish(id) == nil)
    }

    @Test func anAbandonedPassDoesNotFinish() {
        var layout: BackgroundLayout = BackgroundLayout()
        let id: UInt = layout.start(Self.key(400), movesViewportOnly: false)
        layout.abandon()
        #expect(layout.pass == nil)
        #expect(layout.finish(id) == nil)
    }

    @Test func anOldNumberDoesNotFinishANewerPass() {
        var layout: BackgroundLayout = BackgroundLayout()
        let old: UInt = layout.start(Self.key(400), movesViewportOnly: false)
        layout.abandon()
        let new: UInt = layout.start(Self.key(300), movesViewportOnly: false)

        #expect(layout.finish(old) == nil)
        #expect(layout.pass?.id == new)
        #expect(layout.finish(new)?.key == Self.key(300))
    }

    @Test func aChangeIsRememberedOnlyWhileAPassRuns() {
        var layout: BackgroundLayout = BackgroundLayout()
        layout.noteChange()
        let first: UInt = layout.start(Self.key(400), movesViewportOnly: false)
        #expect(layout.pass?.isDirty == false)
        layout.noteChange()
        #expect(layout.finish(first)?.isDirty == true)

        layout.noteChange()
        let second: UInt = layout.start(Self.key(400), movesViewportOnly: false)
        #expect(layout.finish(second)?.isDirty == false)
    }

    private static func key(_ width: CGFloat) -> LayoutJobKey {
        return LayoutJobKey(size: Size(width: width, height: 600), zoom: 1, targetsRevision: 0)
    }
}
