import Foundation

@testable import Engine

// MARK: - MainBlock

final class MainBlock: Sendable {
    private let signal: DispatchSemaphore = DispatchSemaphore(value: 0)

    init() {}

    @MainActor
    convenience init(endedByFramesOf browser: Browser) {
        self.init()
        browser.frameLane.showFrames(with: { [signal] (_: PresentedFrame) in _ = signal.signal() })
    }

    func lookAgain() {
        signal.signal()
    }

    @MainActor
    func hold(for limit: TimeInterval = 10, until isDone: () -> Bool) -> Bool {
        let deadline: DispatchTime = .now() + limit
        while !isDone() {
            guard signal.wait(timeout: deadline) == .success else { return isDone() }
        }
        return true
    }
}
