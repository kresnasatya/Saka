// MARK: - HTTPExchange

enum HTTPExchange {
    static func send(
        _ request: HTTPRequest,
        for content: RequestContent = .get,
        over transport: any HTTPTransport = PlatformServices.backend.httpTransport
    ) async throws -> HTTPResponse {
        let response: HTTPResponse = try await transport.send(request, onRedirect: { await RedirectFollower.follow($0, for: content) })
        await RememberedHeaders.record(response.headers, from: response.url, credentials: content.credentials)
        return response
    }
}
