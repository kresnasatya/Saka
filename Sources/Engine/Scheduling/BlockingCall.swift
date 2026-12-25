import Foundation

// MARK: - BlockingCall

enum BlockingCall {
    static func run<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) -> T? {
        let box: ResultBox<T> = ResultBox()
        let semaphore: DispatchSemaphore = DispatchSemaphore(value: 0)
        Task {
            box.value = try? await work()
            semaphore.signal()
        }
        semaphore.wait()
        return box.value
    }
}

private final class ResultBox<T>: @unchecked Sendable {
    var value: T?
}
