// MARK: - HostScope

struct HostScope: Sendable {
    private let write: @Sendable (String) -> Void
    private let logsRejections: Bool

    static var current: HostScope {
        return HostScope(write: ScriptOutput.write, logsRejections: RejectionLog.isEnabled)
    }

    func run(_ work: () -> Void) {
        ScriptOutput.$write.withValue(write, operation: {
            RejectionLog.$isEnabled.withValue(logsRejections, operation: work)
        })
    }
}
