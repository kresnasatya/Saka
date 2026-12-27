// MARK: - ScriptRequestHost

protocol ScriptRequestHost: AnyObject, Sendable {
    var requestSettings: ScriptRequestSettings? { get }
    var resourceTimeline: JSRuntime? { get }

    func performRequestWork(_ work: @escaping @Sendable () -> Void)
    func finishRequest(_ callback: String, _ id: Int, _ response: [String: String])
}
