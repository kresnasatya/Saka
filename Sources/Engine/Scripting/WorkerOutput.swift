// MARK: - WorkerOutput

enum WorkerOutput: Sendable {
    case message(String)
    case error(ScriptError)
    case ended
}
