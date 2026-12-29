// MARK: - ScriptResources

struct ScriptResources {
    var loaded: Set<String> = []
    var started: Set<NodeID> = []
    var writing: DocumentWriting = DocumentWriting()
}
