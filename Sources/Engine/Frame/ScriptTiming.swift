// MARK: - ScriptTiming

// HTML §4.12.1.1 "prepare the script element": when a classic script of the parser runs.
enum ScriptTiming {
    case inOrder
    case deferred
    case async

    init(_ attributes: [String: String]) {
        if attributes["src"] == nil {
            self = .inOrder
        } else if attributes["async"] != nil {
            self = .async
        } else {
            self = attributes["defer"] == nil ? .inOrder : .deferred
        }
    }
}
