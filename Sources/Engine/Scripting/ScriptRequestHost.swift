// MARK: - ScriptRequestHost

protocol ScriptRequestHost: AnyObject, Sendable {
    var requestSettings: ScriptRequestSettings? { get }
    var resourceTimeline: JSRuntime? { get }

    func performRequestWork(_ work: @escaping @Sendable () -> Void)
    func finishRequest(_ id: Int, _ response: [String: String])
}
