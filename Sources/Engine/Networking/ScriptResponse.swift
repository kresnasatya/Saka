import Foundation

// MARK: - ScriptResponse

// Fetch §2.2.6 "response"
struct ScriptResponse: Sendable {
    enum Kind: String, Sendable {
        case basic
        case cors
        case opaque
        case opaqueRedirect = "opaqueredirect"
    }

    let kind: Kind
    let url: WebURL
    let status: Int
    let headers: [String: String]
    let body: Data

    init(kind: Kind, url: WebURL, status: Int, headers: [String: String], body: Data) {
        self.kind = kind
        self.url = url
        self.status = status
        self.headers = headers
        self.body = body
    }

    // Fetch §2.2.6 "opaque filtered response" and "opaque-redirect filtered response"
    init(hidden kind: Kind, url: WebURL) {
        self.init(kind: kind, url: url, status: 0, headers: [:], body: Data())
    }

    var address: String { String(url.toString().prefix(while: { $0 != "#" })) }

    var headerLines: String {
        return headers
            .sorted(by: { $0.key < $1.key })
            .map({ (name: String, value: String) -> String in "\(name): \(value)\r\n" })
            .joined()
    }
}
