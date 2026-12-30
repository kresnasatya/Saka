// MARK: - HTTPExchange

enum HTTPExchange {
    static func send(
        _ request: HTTPRequest,
        for content: RequestContent,
        over transport: any HTTPTransport = PlatformServices.backend.httpTransport,
        log: NetworkLog? = .ifEnabled
    ) async throws -> HTTPResponse {
        let entry: NetworkLog.Entry? = log?.begin(request)
        do {
            let response: HTTPResponse = try await transport.send(request, onRedirect: { (redirect: HTTPRedirect) -> HTTPRequest? in
                let next: HTTPRequest? = await RedirectFollower.follow(redirect, for: content)
                if let entry: NetworkLog.Entry { log?.redirect(entry, to: redirect.next, followed: next) }
                return next
            })
            if let entry: NetworkLog.Entry { log?.end(entry, with: response) }
            await RememberedHeaders.record(response.headers, from: response.url, for: content)
            return response
        } catch {
            if let entry: NetworkLog.Entry { log?.fail(entry, with: error) }
            throw error
        }
    }
}
