import Foundation

// MARK: - PageHost on the main thread

extension BrowserTab {
    nonisolated func perform(_ work: @escaping Work) {
        let scope: HostScope = .current
        DispatchQueue.main.async(execute: {
            scope.run({ MainActor.assumeIsolated({ work() }) })
        })
    }

    nonisolated func later(_ delay: TimeInterval, _ work: @escaping Work) -> PageWork {
        let page: PageWork = PageWork()
        timers.add(after: delay, for: page, work)
        page.onCancel({ [weak timers] in timers?.forget(page) })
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
