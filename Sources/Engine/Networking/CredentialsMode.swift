// MARK: - CredentialsMode

// Fetch §2.2.5 "credentials mode"
enum CredentialsMode: Sendable {
    case omit
    case sameOrigin(as: WebURL)
    case include

    func allows(_ url: WebURL) -> Bool {
        switch self {
        case .omit: return false
        case .sameOrigin(let page): return page.origin() == url.origin()
        case .include: return true
        }
    }

    var isInclude: Bool {
        if case .include = self { return true }
        return false
    }
}
