import Foundation

// MARK: - Asking the tab

extension Frame {
    var pageRef: PageRef { PageRef(frame: links.id, document: dom.id) }

    @discardableResult
    func later(_ delay: TimeInterval, _ work: @escaping @MainActor @Sendable (Frame) -> Void) -> PageWork? {
        guard let tab else { return nil }
        let ref: PageRef = pageRef
        return tab.later(delay, { [weak tab] in
            guard let frame: Frame = tab?.page(ref) else { return }
            work(frame)
        })
    }

    func perform(_ work: @escaping @MainActor @Sendable (Frame) -> Void) {
        guard let tab else { return }
        let ref: PageRef = pageRef
        tab.perform({ [weak tab] in
            guard let frame: Frame = tab?.page(ref) else { return }
            work(frame)
        })
    }

    @discardableResult
    func fetch<Value: Sendable>(
        _ work: @escaping @Sendable () async -> Value, then: @escaping @MainActor @Sendable (Frame, Value) -> Void
    ) -> PageWork? {
        guard let tab else { return nil }
        let ref: PageRef = pageRef
        return tab.fetch(work, then: { [weak tab] (value: Value) -> Void in
            guard let frame: Frame = tab?.page(ref) else { return }
            then(frame, value)
        })
    }
}
