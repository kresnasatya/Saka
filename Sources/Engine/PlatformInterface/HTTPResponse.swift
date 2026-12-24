import Foundation

// MARK: - HTTPResponse

package struct HTTPResponse: Sendable {
    package let url: URL
    package let status: Int
    package let headers: HTTPHeaders
    package let body: Data

    package init(url: URL, status: Int, headers: HTTPHeaders, body: Data) {
        self.url = url
        self.status = status
        self.headers = headers
        self.body = body
    }
}
