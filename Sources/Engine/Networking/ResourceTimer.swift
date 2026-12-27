import Foundation

// MARK: - ResourceTimer

final class ResourceTimer: @unchecked Sendable {
    let request: ResourceTiming.Request

    private let lock: NSLock = NSLock()
    private var answer: ResourceTiming.Answer?

    init(_ url: WebURL, initiator: String, isCORS: Bool = false) {
        self.request = ResourceTiming.Request(url: url, initiator: initiator, start: Date(), isCORS: isCORS)
    }

    // Fetch §4.1 "fetch response handover": only HTTP and HTTPS requests are reported.
    static func make(for url: WebURL, initiator: String, isCORS: Bool = false) -> ResourceTimer? {
        return url.scheme == "http" || url.scheme == "https" ? ResourceTimer(url, initiator: initiator, isCORS: isCORS) : nil
    }

    func arrived(_ response: HTTPResponse) {
        set(ResourceTiming.Answer(
            url: WebURL(response.url.absoluteString), status: response.status, headers: response.headers.lowercased,
            size: response.body.count, isCached: response.timing?.isFromCache ?? false, end: Date(), http: response.timing
        ))
    }

    func arrived(from url: WebURL, _ response: (status: Int, headers: [String: String], size: Int), isCached: Bool) {
        set(ResourceTiming.Answer(
            url: url, status: response.status, headers: response.headers, size: response.size, isCached: isCached, end: Date(), http: nil
        ))
    }

    func refused() {
        set(nil)
    }

    func finish(for origin: DocumentOrigin) -> ResourceTiming {
        return ResourceTiming(request: request, answer: lock.withLock({ answer }), origin: origin, failure: Date())
    }

    private func set(_ answer: ResourceTiming.Answer?) {
        lock.withLock({ self.answer = answer })
    }
}
