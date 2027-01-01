import Foundation

// MARK: - PageHost

protocol PageHost: AnyObject, Sendable {
    typealias Work = @MainActor @Sendable () -> Void

    func perform(_ work: @escaping Work)
    func later(_ delay: TimeInterval, _ work: @escaping Work) -> PageWork
    func fetch<Value: Sendable>(_ work: @escaping @Sendable () async -> Value, then: @escaping @MainActor @Sendable (Value) -> Void) -> PageWork
}
