// MARK: - ReferrerPolicy

// Referrer Policy §3
enum ReferrerPolicy: String {
    case noReferrer = "no-referrer"
    case noReferrerWhenDowngrade = "no-referrer-when-downgrade"
    case sameOrigin = "same-origin"
    case origin
    case strictOrigin = "strict-origin"
    case originWhenCrossOrigin = "origin-when-cross-origin"
    case strictOriginWhenCrossOrigin = "strict-origin-when-cross-origin"
    case unsafeURL = "unsafe-url"

    // Referrer Policy §8.1: the last value that is known counts, and §3 names the default.
    init(header: String) {
        let known: [ReferrerPolicy] = header.split(separator: ",").compactMap({ (token: Substring) -> ReferrerPolicy? in
            ReferrerPolicy(rawValue: token.lowercased().filter({ !$0.isWhitespace }))
        })
        self = known.last ?? .strictOriginWhenCrossOrigin
    }

    // Referrer Policy §8.3 "determine request's referrer"
    func referrer(from source: WebURL, to target: WebURL) -> WebURL? {
        guard ["http", "https"].contains(source.scheme) else { return nil }
        let full: WebURL = WebURL(String(source.toString().prefix(while: { $0 != "#" })))
        let originOnly: WebURL = WebURL(source.serializedOrigin + "/")
        let isSameOrigin: Bool = source.origin() == target.origin()
        let isDowngrade: Bool = source.scheme == "https" && target.scheme == "http"
        switch self {
        case .noReferrer: return nil
        case .noReferrerWhenDowngrade: return isDowngrade ? nil : full
        case .sameOrigin: return isSameOrigin ? full : nil
        case .origin: return originOnly
        case .strictOrigin: return isDowngrade ? nil : originOnly
        case .originWhenCrossOrigin: return isSameOrigin ? full : originOnly
        case .strictOriginWhenCrossOrigin: return isSameOrigin ? full : isDowngrade ? nil : originOnly
        case .unsafeURL: return full
        }
    }
}
