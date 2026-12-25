// MARK: - ScriptErrorReport

struct ScriptErrorReport {
    private static let callLimit: Int = 10

    let script: String
    let error: ScriptError

    var text: String {
        let calls: [Substring] = (error.stack ?? "").split(separator: "\n", maxSplits: Self.callLimit)
        let shown: [String] = calls.prefix(Self.callLimit).map({ "\n    at \($0)" })
        return "Script \(script) crashed: \(error.message)" + shown.joined()
    }
}
