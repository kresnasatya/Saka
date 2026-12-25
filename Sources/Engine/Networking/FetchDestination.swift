// MARK: - FetchDestination

enum FetchDestination {
    case script(nonce: String, isParserInserted: Bool)
    case style(nonce: String)
    case image
    case frame
    case connect
    case worker

    // CSP Level 3 §6.8.3: the directives that can decide a request, most specific first.
    var directives: [String] {
        switch self {
        case .script: return ["script-src-elem", "script-src", "default-src"]
        case .style: return ["style-src-elem", "style-src", "default-src"]
        case .image: return ["img-src", "default-src"]
        case .frame: return ["frame-src", "child-src", "default-src"]
        case .connect: return ["connect-src", "default-src"]
        case .worker: return ["worker-src", "child-src", "script-src", "default-src"]
        }
    }

    var nonce: String {
        switch self {
        case .script(let nonce, _), .style(let nonce): return nonce
        case .image, .frame, .connect, .worker: return ""
        }
    }
}
