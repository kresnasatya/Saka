// MARK: - ScriptRequestHost

protocol ScriptRequestHost: AnyObject, Sendable {
    var requestSettings: ScriptRequestSettings? { get }
    var resourceTimeline: JSRuntime? { get }

    func fetchRequest<Value: Sendable>(_ work: @escaping @Sendable () async -> Value, then: @escaping @Sendable (Value) -> Void) -> PageWork?
    func finishRequest(_ name: String, _ id: Int, _ response: [String: String])
}
