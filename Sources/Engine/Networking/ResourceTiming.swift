import Foundation

// MARK: - ResourceTiming

struct ResourceTiming: Sendable {
    struct Request: Sendable {
        let url: WebURL
        let initiator: String
        let start: Date
        var isCORS: Bool = false
    }

    // Fetch §2.2.6 "response"
    struct Answer: Sendable {
        let url: WebURL
        let status: Int
        let headers: [String: String]
        let size: Int
        let isCached: Bool
        let end: Date
        let http: HTTPTiming?
    }

    let request: Request
    let answer: Answer?
    let origin: DocumentOrigin
    let failure: Date

    private var isNavigation: Bool { request.initiator == "navigation" }

    // MARK: - What a page may see

    // Fetch §4.11 "TAO check": once a request has left the page's origin, every answer has to allow it.
    private var showsTimes: Bool {
        return isNavigation || visits.allSatisfy({ $0.isOwn || allows($0.headers["timing-allow-origin"]) })
    }

    // Navigation Timing §6.1: a page does not learn about redirects on other origins.
    private var showsRedirects: Bool {
        guard isNavigation, let answer: Answer else { return showsTimes }
        return (answer.http?.redirects ?? []).allSatisfy({ WebURL($0.url.absoluteString).origin() == answer.url.origin() })
    }

    // Fetch §4.1 "main fetch": an answer from another origin is opaque, unless the request asked for it
    // with CORS.
    private var isOpaque: Bool {
        return !isNavigation && !request.isCORS && !visits.allSatisfy({ $0.isOwn })
    }

    private var visits: [(isOwn: Bool, headers: [String: String])] {
        guard let answer: Answer else { return [(false, [:])] }
        var isOwn: Bool = true
        return ((answer.http?.redirects ?? []).map({ (WebURL($0.url.absoluteString), $0.headers.lowercased) }) + [(answer.url, answer.headers)])
            .map({ (url: WebURL, headers: [String: String]) -> (isOwn: Bool, headers: [String: String]) in
                isOwn = isOwn && origin.isOrigin(of: url)
                return (isOwn, headers)
            })
    }

    private func allows(_ header: String?) -> Bool {
        let values: [String] = (header ?? "").split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) })
        return values.contains("*") || values.contains(origin.serialized)
    }
}

// MARK: - Script value

extension ResourceTiming: ScriptResult {
    var scriptValue: ScriptValue {
        var values: [String: ScriptValue] = [
            "name": .string(request.url.toString()), "initiatorType": .string(request.initiator), "startTime": Self.time(request.start),
            "responseEnd": Self.time(answer?.http?.responseEnd ?? answer?.end ?? failure), "fetchStart": Self.time(request.start),
        ]
        if let answer: Answer, showsTimes { values.merge(times(of: answer), uniquingKeysWith: { _, new in new }) }
        if let answer: Answer, !isOpaque { values.merge(body(of: answer), uniquingKeysWith: { _, new in new }) }
        return .object(values)
    }

    // Fetch §2.6 "clamp and coarsen connection timing info": a connection that was open already has the
    // time at which the request began. The system rounds its times, so Saka shows no step before the
    // one it follows.
    private func times(of answer: Answer) -> [String: ScriptValue] {
        let delivery: ScriptValue = .string(answer.isCached ? "cache" : "")
        guard let http: HTTPTiming = answer.http else { return ["deliveryType": delivery] }
        let begin: Date = http.redirects.isEmpty ? request.start : http.fetchStart ?? request.start
        var last: Date = begin
        func next(_ date: Date?) -> Date {
            last = max(last, date ?? last)
            return last
        }
        var times: [String: ScriptValue] = ["fetchStart": Self.time(begin), "nextHopProtocol": .string(http.protocolName), "deliveryType": delivery]
        times["domainLookupStart"] = Self.time(next(http.domainLookupStart))
        times["domainLookupEnd"] = Self.time(next(http.domainLookupEnd))
        times["connectStart"] = Self.time(next(http.connectStart))
        if answer.url.scheme == "https" { times["secureConnectionStart"] = Self.time(next(http.secureConnectionStart)) }
        times["connectEnd"] = Self.time(next(http.connectEnd))
        times["requestStart"] = Self.time(http.requestStart.map({ next($0) }))
        times["responseStart"] = Self.time(http.responseStart.map({ next($0) }))
        times["responseEnd"] = Self.time(next(http.responseEnd ?? answer.end))
        if showsRedirects, !http.redirects.isEmpty {
            times["redirectStart"] = Self.time(http.redirectStart ?? request.start)
            times["redirectEnd"] = Self.time(http.redirectEnd ?? begin)
            times["redirectCount"] = .number(Double(http.redirects.count))
        }
        return times
    }

    // Resource Timing §3.4: the constant 300 stands for the headers.
    private func body(of answer: Answer) -> [String: ScriptValue] {
        let encoded: Int = answer.isCached ? answer.size : answer.http?.encodedSize ?? answer.size
        let isLocal: Bool = answer.isCached && showsTimes
        return [
            "encodedBodySize": .number(Double(encoded)), "decodedBodySize": .number(Double(answer.size)),
            "transferSize": .number(isLocal ? 0 : Double(encoded + 300)), "responseStatus": .number(Double(answer.status)),
            "contentType": .string(MIMEType.essence(answer.headers["content-type"])),
        ]
    }

    private static func time(_ date: Date?) -> ScriptValue {
        return .number(date.map({ $0.timeIntervalSince1970 * 1000 }) ?? 0)
    }
}
