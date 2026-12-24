// MARK: - HTTPExchange

enum HTTPExchange {
    static func send(
        _ request: HTTPRequest,
        over transport: any HTTPTransport = PlatformServices.backend.httpTransport
    ) async throws -> HTTPResponse {
        let response: HTTPResponse = try await transport.send(request, onRedirect: RedirectFollower.follow)
        await RememberedHeaders.record(response.headers, from: response.url)
        return response
    }
}
