import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct HTTPTransportTests {
    private let transport: any HTTPTransport = PlatformServices.backend.httpTransport

    @Test func sendsMethodHeadersAndBody() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("<p>hi</p>"))
        defer { server.stop() }
        let address: String = try await server.start()
        var request: HTTPRequest = Self.request(address)
        request.method = "POST"
        request.headers["Cookie"] = "a=1"
        request.body = Data("name=saka".utf8)

        let response: HTTPResponse = try await transport.send(request, onRedirect: Self.keep)

        #expect(server.requests == [LocalPageServer.Request(method: "POST", body: "name=saka")])
        #expect(server.cookies == ["a=1"])
        #expect(response.status == 200)
        #expect(response.url.absoluteString == address)
        #expect(response.headers["content-type"] == "text/html")
        #expect(response.body == Data("<p>hi</p>".utf8))
    }

    @Test func redirectIsReportedAndTheAnswerIsSent() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(""))
        defer { server.stop() }
        let port: Int = WebURL(try await server.start()).port
        let cookie: String = "hop=1"
        server.setReply(.signIn(cookie: cookie, page: "<p>in</p>"))

        let response: HTTPResponse = try await transport.send(
            Self.request("http://127.0.0.1:\(port)/first"),
            onRedirect: { (redirect: HTTPRedirect) -> HTTPRequest in
                #expect(redirect.source.path == "/first")
                #expect(redirect.next.url.path == "/page")
                #expect(redirect.headers["Set-Cookie"] == cookie)
                var next: HTTPRequest = redirect.next
                next.url = URL(string: "http://127.0.0.1:\(port)/changed")!
                next.headers["Cookie"] = cookie
                return next
            }
        )

        #expect(server.cookies == [nil, cookie])
        #expect(response.url.path == "/changed")
        #expect(response.body == Data("<p>in</p>".utf8))
    }

    @Test func headerRemovedOnARedirectIsNotSent() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(""))
        defer { server.stop() }
        let port: Int = WebURL(try await server.start()).port
        server.setReply(.canonicalHost("127.0.0.1:\(port)", page: ""))
        var request: HTTPRequest = Self.request("http://[::1]:\(port)/page")
        request.headers["Cookie"] = "a=1"

        _ = try await transport.send(
            request,
            onRedirect: { (redirect: HTTPRedirect) -> HTTPRequest in
                var next: HTTPRequest = redirect.next
                next.headers["Cookie"] = nil
                return next
            }
        )

        #expect(server.cookies == ["a=1", nil])
    }

    @Test func cookiesAreLeftToTheEngine() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(""))
        defer { server.stop() }
        let port: Int = WebURL(try await server.start()).port
        server.setReply(.canonicalHost("127.0.0.1:\(port)", page: "", cookies: ["own=1"]))
        let request: HTTPRequest = Self.request("http://127.0.0.1:\(port)/page")

        _ = try await transport.send(request, onRedirect: Self.keep)
        _ = try await transport.send(request, onRedirect: Self.keep)

        #expect(server.cookies == [nil, nil])
    }

    @Test func everyRequestReachesTheServerWithoutExtraCacheHeaders() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .answer(status: 200, headers: ["Cache-Control": "max-age=600"], body: "x"))
        defer { server.stop() }
        let request: HTTPRequest = Self.request(try await server.start())

        for _ in 0..<2 {
            _ = try await transport.send(request, onRedirect: Self.keep)
            try await Task.sleep(for: .milliseconds(100))
        }

        #expect(server.requests.count == 2)
        #expect(server.heads.allSatisfy({ !$0.lowercased().contains("cache-control") && !$0.lowercased().contains("pragma") }))
    }

    @Test func serverThatHangsUpThrowsAURLError() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .hangUp)
        defer { server.stop() }
        let request: HTTPRequest = Self.request(try await server.start())

        await #expect(throws: URLError.self) {
            try await transport.send(request, onRedirect: Self.keep)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellingTheTaskStopsTheRequest() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .silence)
        defer { server.stop() }
        let request: HTTPRequest = Self.request(try await server.start())
        let transport: any HTTPTransport = transport
        let sending: Task<HTTPResponse, any Error> = Task {
            try await transport.send(request, onRedirect: Self.keep)
        }
        while server.requests.isEmpty {
            try await Task.sleep(for: .milliseconds(5))
        }

        sending.cancel()

        let error: URLError? = await #expect(throws: URLError.self) { try await sending.value }
        #expect(error?.code == .cancelled)
    }

    private static func request(_ address: String) -> HTTPRequest {
        HTTPRequest(method: "GET", url: URL(string: address)!, headers: HTTPHeaders(), body: nil)
    }

    @Sendable private static func keep(_ redirect: HTTPRedirect) async -> HTTPRequest {
        redirect.next
    }
}
