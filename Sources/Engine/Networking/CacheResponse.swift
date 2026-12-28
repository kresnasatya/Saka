import Foundation

// MARK: - CacheResponse

struct CacheResponse: Sendable {
    let status: Int
    let headers: [String: String]
    let body: Data

    var size: Int {
        return headers.reduce(body.count, { $0 + $1.key.utf8.count + $1.value.utf8.count })
    }

    var forDisk: CacheResponse? {
        guard MIMEType.isPartOfAPage(headers["content-type"]) else { return nil }
        let isCookie: Set<String> = ["set-cookie", "set-cookie2"]
        return CacheResponse(status: status, headers: headers.filter({ !isCookie.contains($0.key) }), body: body)
    }
}
