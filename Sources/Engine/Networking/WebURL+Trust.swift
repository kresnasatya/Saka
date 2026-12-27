// MARK: - Trust

extension WebURL {
    // Secure Contexts §3.2 "Is url potentially trustworthy?"
    var isTrustworthy: Bool {
        switch scheme {
        case "https", "file", "data", "about", "wss": return true
        case "blob": return blobEntry?.origin.address?.isTrustworthy ?? false
        default: return Self.isThisComputer(host.lowercased())
        }
    }

    // Secure Contexts §3.1 "Is origin potentially trustworthy?"
    private static func isThisComputer(_ host: String) -> Bool {
        if host == "localhost" || host.hasSuffix(".localhost") || host == "::1" || host == "[::1]" { return true }
        return IPAddress.isV4(host) && host.hasPrefix("127.")
    }
}
