// MARK: - InlineScriptKind

enum InlineScriptKind {
    case element(nonce: String)
    case eventHandler

    // CSP Level 3 §6.8.3: the directives that can decide inline code, most specific first.
    var directives: [String] {
        switch self {
        case .element: return ["script-src-elem", "script-src", "default-src"]
        case .eventHandler: return ["script-src-attr", "script-src", "default-src"]
        }
    }

    // CSP Level 3 §6.7.3.3: nonces apply to script elements only.
    var nonce: String {
        switch self {
        case .element(let nonce): return nonce
        case .eventHandler: return ""
        }
    }
}
