import Foundation

class NetworkTaskRunner: @unchecked Sendable {
    private var tasks: [NetworkTask] = []
    private let queue: DispatchQueue = DispatchQueue(
        label: "browser.networking",
        qos: .userInitiated
    )
    private var isRunning: Bool = false

    func schedule<T: Sendable>(name: String, _ work: @escaping () async -> T) async -> T {
        let cancellation: WorkCancellation = WorkCancellation()
        return await withTaskCancellationHandler(operation: {
            await withCheckedContinuation({ (continuation: CheckedContinuation<T, Never>) in
                scheduleTask(
                    NetworkTask(name: name) {
                        let running: Task<T, Never> = Task { await work() }
                        cancellation.attach({ running.cancel() })
                        continuation.resume(returning: await running.value)
                    })
            })
        }, onCancel: { cancellation.cancel() })
    }

    func scheduleTask(_ task: NetworkTask) {
        queue.async {
            self.tasks.append(task)
            if !self.isRunning {
                self.isRunning = true
                self.runNext()
            }
        }
    }

    private func runNext() {
        guard let task = tasks.first else {
            isRunning = false
            return
        }
        tasks.removeFirst()

        Task {
            await task.run()
            self.queue.async {
                self.runNext()
            }
        }
    }
}

// MARK: - WorkCancellation

private final class WorkCancellation: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var isCancelled: Bool = false
    private var stop: (@Sendable () -> Void)?

    func attach(_ stop: @escaping @Sendable () -> Void) {
        let isTooLate: Bool = lock.withLock({
            self.stop = stop
            return isCancelled
        })
        if isTooLate { stop() }
    }

    func cancel() {
        let stop: (@Sendable () -> Void)? = lock.withLock({
            isCancelled = true
            return self.stop
        })
        stop?()
    }
}
