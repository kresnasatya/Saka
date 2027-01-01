import Foundation

// MARK: - PageHost on the main thread

extension BrowserTab {
    nonisolated func perform(_ work: @escaping Work) {
        Task(operation: { @MainActor in work() })
    }

    nonisolated func later(_ delay: TimeInterval, _ work: @escaping Work) -> PageWork {
        let page: PageWork = PageWork()
        let task: Task<Void, Never> = Task(operation: { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled, !page.isCancelled else { return }
            work()
            page.complete()
        })
        page.onCancel({ task.cancel() })
        return page
    }

    nonisolated func fetch<Value: Sendable>(
        _ work: @escaping @Sendable () async -> Value, then: @escaping @MainActor @Sendable (Value) -> Void
    ) -> PageWork {
        let page: PageWork = PageWork()
        let task: Task<Void, Never> = Task(operation: {
            let value: Value = await work()
            perform({
                guard !page.isCancelled else { return }
                then(value)
                page.complete()
            })
        })
        page.onCancel({ task.cancel() })
        return page
    }

    func page(_ ref: PageRef) -> Frame? {
        guard let frame: Frame = frame(ref.frame), frame.dom.id == ref.document else { return nil }
        return frame
    }
}
