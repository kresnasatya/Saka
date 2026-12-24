import Foundation

// MARK: - HTTPRequest

package struct HTTPRequest: Sendable {
    package var method: String
    package var url: URL
    package var headers: HTTPHeaders
    package var body: Data?

    package init(method: String, url: URL, headers: HTTPHeaders, body: Data?) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
    }
}
