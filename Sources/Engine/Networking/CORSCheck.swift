import Foundation

// MARK: - CORSCheck

struct CORSCheck {
    let origin: String
    let includesCredentials: Bool

    // Fetch §4.10 "CORS check"
    func allowsReading(_ headers: [String: String]) -> Bool {
        let allowed: String? = headers["access-control-allow-origin"]
        if !includesCredentials { return allowed == "*" || allowed == origin }
        return allowed == origin && headers["access-control-allow-credentials"] == "true"
    }

    // Fetch §4.8 "CORS-preflight fetch": "*" counts only without credentials, and never covers
    // the Authorization header.
    func allowsSending(_ content: RequestContent, preflightHeaders headers: [String: String]) -> Bool {
        let methods: [String] = Self.list(headers["access-control-allow-methods"])
        let names: Set<String> = Set(Self.list(headers["access-control-allow-headers"]).map({ $0.lowercased() }))
        guard HTTPMethod.isSafelisted(content.method) || methods.contains(content.method) || isWildcard(methods) else { return false }
        return content.unsafeHeaderNames.allSatisfy({ (name: String) -> Bool in
            names.contains(name) || (name != "authorization" && isWildcard(names))
        })
    }

    // Fetch §2.2.2 "CORS-safelisted response-header name"
    func visible(_ headers: [String: String]) -> [String: String] {
        let exposed: Set<String> = Set(Self.list(headers["access-control-expose-headers"]).map({ $0.lowercased() }))
        return headers.filter({ (name: String, _: String) -> Bool in
            Self.alwaysVisible.contains(name) || exposed.contains(name) || isWildcard(exposed)
        })
    }

    private static let alwaysVisible: Set<String> = [
        "cache-control", "content-language", "content-length", "content-type", "expires", "last-modified", "pragma",
    ]

    private func isWildcard(_ values: some Collection<String>) -> Bool {
        return !includesCredentials && values.contains("*")
    }

    private static func list(_ value: String?) -> [String] {
        return (value ?? "").split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) })
    }
}
