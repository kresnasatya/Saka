import Foundation

// MARK: - PageHost on the main thread

extension BrowserTab {
    nonisolated func perform(_ work: @escaping Work) {
        DispatchQueue.main.async(execute: { MainActor.assumeIsolated({ work() }) })
    }

    nonisolated func later(_ delay: TimeInterval, _ work: @escaping Work) -> PageWork {
        let page: PageWork = PageWork()
        let item: DispatchWorkItem = DispatchWorkItem(block: {
            guard !page.isCancelled else { return }
            MainActor.assumeIsolated({ work() })
        })
        page.onCancel({ item.cancel() })
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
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
