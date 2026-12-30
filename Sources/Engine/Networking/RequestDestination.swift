// MARK: - RequestDestination

// Fetch §2.2.5 "destination", with the token that Fetch Metadata §2.1 gives to the empty one
enum RequestDestination: String, Sendable {
    case document
    case iframe
    case style
    case script
    case image
    case worker
    case empty

    // Fetch §2.2.5 "mode"
    var mode: RequestMode {
        switch self {
        case .document, .iframe: return .navigate
        case .style, .script, .image: return .noCORS
        case .worker: return .sameOrigin
        case .empty: return .cors
        }
    }

    // Fetch §4 "fetch", the value of `Accept`, and §2.2.2 "document `Accept` header value"
    var accept: String {
        switch self {
        case .document, .iframe: return "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
        case .style: return "text/css,*/*;q=0.1"
        case .image: return "image/png,image/svg+xml,image/*;q=0.8,*/*;q=0.5"
        case .script, .worker, .empty: return "*/*"
        }
    }
}
