import Foundation

@testable import Engine

// MARK: - ShownFrames

final class ShownFrames: @unchecked Sendable {
    let mainBlock: MainBlock = MainBlock()
    private let lock: NSLock = NSLock()
    private var frames: [(frame: PresentedFrame, onMain: Bool)] = []

    @MainActor
    init(_ browser: Browser) {
        browser.frameLane.showFrames(with: { [weak self] (frame: PresentedFrame) in
            guard let self else { return }
            self.lock.withLock({ self.frames.append((frame, Thread.isMainThread)) })
            self.mainBlock.lookAgain()
        })
    }

    var all: [PresentedFrame] { lock.withLock({ frames.map(\.frame) }) }
    var countAwayFromMain: Int { lock.withLock({ frames.filter({ !$0.onMain }).count }) }
}
