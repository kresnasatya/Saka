import Foundation

// MARK: - HTTPTiming

// Fetch §2 "fetch timing info" and §2.6 "connection timing info": a time that was not measured, for example
// because an open connection was used again, is nil.
package struct HTTPTiming: Sendable {
    package var redirects: [HTTPRedirectHop] = []
    package var redirectStart: Date?
    package var redirectEnd: Date?
    package var fetchStart: Date?
    package var domainLookupStart: Date?
    package var domainLookupEnd: Date?
    package var connectStart: Date?
    package var secureConnectionStart: Date?
    package var connectEnd: Date?
    package var requestStart: Date?
    package var responseStart: Date?
    package var responseEnd: Date?
    package var protocolName: String = ""
    package var encodedSize: Int = 0
    package var isFromCache: Bool = false

    package init() {}
}

// MARK: - HTTPRedirectHop

package struct HTTPRedirectHop: Sendable {
    package let url: URL
    package let headers: HTTPHeaders

    package init(url: URL, headers: HTTPHeaders) {
        self.url = url
        self.headers = headers
    }
}
