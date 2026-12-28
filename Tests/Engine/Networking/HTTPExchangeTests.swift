import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct HTTPExchangeTests {
    @Test func headersOfTheFinalResponseAreRemembered() async throws {
        let host: String = "exchange-final.test"
        let transport: ScriptedTransport = ScriptedTransport(reply: { (request: HTTPRequest, _) -> HTTPResponse in
            Self.response(to: request, headers: ["strict-transport-security": "max-age=600", "set-cookie": "s=final"])
        })

        let response: HTTPResponse = try await HTTPExchange.send(Self.request("https://\(host)/"), over: transport)
        let remembered: Bool = await HSTSStore.shared.isKnown(host)
        await HSTSStore.shared.note("max-age=0", from: WebURL("https://\(host)/"))

        #expect(response.status == 200)
        #expect(remembered)
        #expect(await Self.cookie(for: host) == "s=final")
    }

    @Test func redirectsReportedByTheTransportGetTheEngineRules() async throws {
        let host: String = "exchange-redirect.test"
        let transport: ScriptedTransport = ScriptedTransport(reply: { (request: HTTPRequest, onRedirect: HTTPRedirectHandler) -> HTTPResponse in
            let redirect: HTTPRedirect = HTTPRedirect(
                source: request.url,
                headers: HTTPHeaders(["Set-Cookie": "s=hop"]),
                next: Self.request("https://\(host)/next")
            )
            return Self.response(to: try #require(await onRedirect(redirect)), headers: [:])
        })

        let response: HTTPResponse = try await HTTPExchange.send(Self.request("https://\(host)/"), over: transport)

        #expect(response.url.absoluteString == "https://\(host)/next")
        #expect(String(decoding: response.body, as: UTF8.self) == "s=hop")
    }

    @Test func transportErrorReachesTheCallerUnchanged() async {
        let transport: ScriptedTransport = ScriptedTransport(reply: { (_, _) -> HTTPResponse in
            throw URLError(.serverCertificateUntrusted)
        })

        let error: URLError? = await #expect(throws: URLError.self) {
            try await HTTPExchange.send(Self.request("https://exchange-error.test/"), over: transport)
        }

        #expect(error?.code == .serverCertificateUntrusted)
    }

    @Test func failureAfterARedirectKeepsTheCookieOfThatRedirect() async {
        let host: String = "exchange-late-error.test"
        let transport: ScriptedTransport = ScriptedTransport(reply: { (request: HTTPRequest, onRedirect: HTTPRedirectHandler) -> HTTPResponse in
            let redirect: HTTPRedirect = HTTPRedirect(
                source: request.url, headers: HTTPHeaders(["Set-Cookie": "s=kept"]), next: request
            )
            _ = await onRedirect(redirect)
            throw URLError(.networkConnectionLost)
        })

        await #expect(throws: URLError.self) {
            try await HTTPExchange.send(Self.request("https://\(host)/"), over: transport)
        }

        #expect(await Self.cookie(for: host) == "s=kept")
    }

    private static func request(_ address: String) -> HTTPRequest {
        HTTPRequest(method: "GET", url: URL(string: address)!, headers: HTTPHeaders(), body: nil)
    }

    private static func response(to request: HTTPRequest, headers: [String: String]) -> HTTPResponse {
        HTTPResponse(
            url: request.url, status: 200, headers: HTTPHeaders(headers), body: Data((request.headers["Cookie"] ?? "").utf8)
        )
    }

    private static func cookie(for host: String) async -> String? {
        await CookieJar.shared.header(for: WebURL("https://\(host)/"), method: "GET", by: .user)
    }
}

// MARK: - ScriptedTransport

private struct ScriptedTransport: HTTPTransport {
    let reply: @Sendable (HTTPRequest, HTTPRedirectHandler) async throws -> HTTPResponse

    func send(_ request: HTTPRequest, onRedirect: @escaping HTTPRedirectHandler) async throws -> HTTPResponse {
        try await reply(request, onRedirect)
    }
}
