// MARK: - ScriptResources

struct ScriptResources {
    var loaded: Set<String> = []
    var started: Set<NodeID> = []
    // HTML §4.12.1 "force async"
    var forcedAsync: Set<NodeID> = []
    var writing: DocumentWriting = DocumentWriting()

    mutating func forget(_ freed: [NodeID]) {
        started.subtract(freed)
        forcedAsync.subtract(freed)
        writing.parserScripts.subtract(freed)
    }
}
