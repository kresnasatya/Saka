import Foundation

// MARK: - RenderSlot

final class RenderSlot: @unchecked Sendable {
    private let condition: NSCondition = NSCondition()
    private var result: RenderResult?

    func put(_ finished: consuming RenderResult) {
        let finished: RenderResult = finished
        condition.withLock({
            result = finished
            condition.broadcast()
        })
    }

    func take() -> RenderResult {
        return condition.withLock({ () -> RenderResult in
            while true {
                if let finished: RenderResult = result {
                    result = nil
                    return finished
                }
                condition.wait()
            }
        })
    }
}

// MARK: - RenderInputHandoff

final class RenderInputHandoff: @unchecked Sendable {
    private var input: RenderInput?

    init(_ input: consuming RenderInput) {
        self.input = input
    }

    func take() -> RenderInput {
        guard let input: RenderInput = input else {
            preconditionFailure("The render input was already taken")
        }
        self.input = nil
        return input
    }
}
