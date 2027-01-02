import Foundation

@testable import Engine

// MARK: - Settle

extension Browser {
    @MainActor
    func settle(until isDone: () -> Bool = { true }) async -> Bool {
        return await ScriptedSite.wait({
            advanceFrame()
            _ = await ScriptedSite.wait({ isRenderIdle })
            return isRenderIdle && isDone()
        })
    }

    @MainActor
    func settle(untilWidth width: CGFloat) async -> Bool {
        return await settle(until: { presentedFrame.displayedLayoutSize.width == width })
    }
}
