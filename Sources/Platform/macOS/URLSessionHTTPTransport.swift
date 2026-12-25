import Engine
import Foundation

// MARK: - URLSessionHTTPTransport

struct URLSessionHTTPTransport: HTTPTransport {
    func send(_ request: HTTPRequest, onRedirect: @escaping HTTPRedirectHandler) async throws -> HTTPResponse {
        var outgoing: URLRequest = URLRequest(url: request.url)
        outgoing.httpMethod = request.method
        outgoing.httpShouldHandleCookies = false
        outgoing.httpBody = request.body
        for (name, value) in request.headers.values {
            outgoing.setValue(value, forHTTPHeaderField: name)
        }

        let (data, response): (Data, URLResponse) = try await URLSession.shared.data(
            for: outgoing, delegate: RedirectDelegate(onRedirect: onRedirect)
        )
        guard let answer: HTTPURLResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return HTTPResponse(
            url: answer.url ?? request.url, status: answer.statusCode, headers: HTTPHeaders(answer), body: data
        )
    }
}

// MARK: - RedirectDelegate

private final class RedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let onRedirect: HTTPRedirectHandler

    init(onRedirect: @escaping HTTPRedirectHandler) {
        self.onRedirect = onRedirect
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
