import Engine
import Foundation

// MARK: - URLSessionHTTPTransport

struct URLSessionHTTPTransport: HTTPTransport {
    private let session: URLSession = {
        let configuration: URLSessionConfiguration = .default
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    func send(_ request: HTTPRequest, onRedirect: @escaping HTTPRedirectHandler) async throws -> HTTPResponse {
        var outgoing: URLRequest = URLRequest(url: request.url)
        outgoing.httpMethod = request.method
        outgoing.httpShouldHandleCookies = false
        outgoing.httpBody = request.body
        for (name, value) in request.headers.values {
            outgoing.setValue(value, forHTTPHeaderField: name)
        }

        let delegate: TaskDelegate = TaskDelegate(onRedirect: onRedirect)
        let (data, response): (Data, URLResponse) = try await session.data(for: outgoing, delegate: delegate)
        guard let answer: HTTPURLResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        var result: HTTPResponse = HTTPResponse(
            url: answer.url ?? request.url, status: answer.statusCode, headers: HTTPHeaders(answer), body: data
        )
        result.timing = delegate.timing
        return result
    }
}

// MARK: - TaskDelegate

private final class TaskDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onRedirect: HTTPRedirectHandler
    private let lock: NSLock = NSLock()
    private var measured: HTTPTiming?

    init(onRedirect: @escaping HTTPRedirectHandler) {
        self.onRedirect = onRedirect
    }

    var timing: HTTPTiming? { lock.withLock({ measured }) }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        let timing: HTTPTiming? = HTTPTiming(metrics)
        lock.withLock({ measured = timing })
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest: URLRequest
    ) async -> URLRequest? {
        guard let source: URL = response.url, let target: URL = newRequest.url else { return newRequest }
        let proposed: HTTPRequest = HTTPRequest(
            method: newRequest.httpMethod ?? "GET",
            url: target,
            headers: HTTPHeaders(newRequest.allHTTPHeaderFields ?? [:]),
            body: newRequest.httpBody
        )
        guard let answer: HTTPRequest = await onRedirect(
            HTTPRedirect(source: source, headers: HTTPHeaders(response), next: proposed)
        ) else { return nil }
        return Self.apply(answer, replacing: proposed, to: newRequest)
    }

    private static func apply(_ answer: HTTPRequest, replacing proposed: HTTPRequest, to request: URLRequest) -> URLRequest {
        var updated: URLRequest = request
        updated.url = answer.url
        updated.httpMethod = answer.method
        if answer.body != proposed.body {
            updated.httpBody = answer.body
        }
        for name: String in proposed.headers.values.keys where answer.headers[name] == nil {
            updated.setValue(nil, forHTTPHeaderField: name)
        }
        for (name, value) in answer.headers.values {
            updated.setValue(value, forHTTPHeaderField: name)
        }
        return updated
    }
}

// MARK: - HTTPTiming conversion

extension HTTPTiming {
    fileprivate init?(_ metrics: URLSessionTaskMetrics) {
        guard let last: URLSessionTaskTransactionMetrics = metrics.transactionMetrics.last else { return nil }
        self.init()
        let earlier: ArraySlice<URLSessionTaskTransactionMetrics> = metrics.transactionMetrics.dropLast()
        redirects = earlier.compactMap({ (hop: URLSessionTaskTransactionMetrics) -> HTTPRedirectHop? in
            guard let url: URL = hop.request.url, let response: HTTPURLResponse = hop.response as? HTTPURLResponse else { return nil }
            return HTTPRedirectHop(url: url, headers: HTTPHeaders(response))
        })
        redirectStart = earlier.first?.fetchStartDate
        redirectEnd = earlier.last?.responseEndDate
        fetchStart = last.fetchStartDate
        domainLookupStart = last.domainLookupStartDate
        domainLookupEnd = last.domainLookupEndDate
        connectStart = last.connectStartDate
        secureConnectionStart = last.secureConnectionStartDate
        connectEnd = last.connectEndDate
        requestStart = last.requestStartDate
        responseStart = last.responseStartDate
        responseEnd = last.responseEndDate
        protocolName = last.networkProtocolName ?? ""
        encodedSize = Int(last.countOfResponseBodyBytesReceived)
    }
}

// MARK: - HTTPHeaders conversion

extension HTTPHeaders {
    fileprivate init(_ response: HTTPURLResponse) {
        self.init()
        for (key, value) in response.allHeaderFields {
            if let name: String = key as? String, let value: String = value as? String {
                self[name] = value
            }
        }
    }
}
