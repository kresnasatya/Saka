import Foundation

// MARK: - LayoutSlot

final class LayoutSlot: @unchecked Sendable {
    private let condition: NSCondition = NSCondition()
    private var result: FinishedLayout?

    func put(_ finished: FinishedLayout) {
        condition.withLock({
            result = finished
            condition.broadcast()
        })
    }

    func take() -> FinishedLayout {
        return condition.withLock({ () -> FinishedLayout in
            while true {
                if let finished: FinishedLayout = result {
                    result = nil
                    return finished
                }
                condition.wait()
            }
        })
    }
}
