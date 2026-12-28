// MARK: - ScriptOutput

enum ScriptOutput {
    @TaskLocal static var write: @Sendable (String) -> Void = { print($0) }
}
