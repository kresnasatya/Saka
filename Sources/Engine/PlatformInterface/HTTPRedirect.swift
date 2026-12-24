import Foundation

// MARK: - HTTPRedirect

package struct HTTPRedirect: Sendable {
    package let source: URL
    package let headers: HTTPHeaders
    package let next: HTTPRequest

    package init(source: URL, headers: HTTPHeaders, next: HTTPRequest) {
        self.source = source
        self.headers = headers
        self.next = next
    }
}
