// MARK: - ScriptResponse

struct ScriptResponse: Sendable {
    let url: WebURL
    let status: Int
    let headers: [String: String]
    let body: String
}
