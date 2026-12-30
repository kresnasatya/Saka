import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct NetworkLogTests {
    private struct Transport: HTTPTransport {
        let answer: @Sendable (HTTPRequest, HTTPRedirectHandler) async throws -> HTTPResponse

        func send(_ request: HTTPRequest, onRedirect: @escaping HTTPRedirectHandler) async throws -> HTTPResponse {
            return try await answer(request, onRedirect)
        }
    }

    private final class Lines: @unchecked Sendable {
        private let lock: NSLock = NSLock()
        private var lines: [String] = []

        var all: [String] { lock.withLock({ lines }) }

        func add(_ line: String) {
            lock.withLock({ lines.append(line) })
        }
    }

    private static let address: URL = URL(string: "https://network-log.test/a?token=secret&b=2")!
    private static let request: HTTPRequest = HTTPRequest(
        method: "POST", url: address, headers: HTTPHeaders(["Cookie": "login=secret", "Accept": "*/*", "Sec-Fetch-Site": "same-origin"]), body: Data("secret".utf8)
    )

    private func answer(_ status: Int, _ headers: [String: String] = [:], at url: URL = address) -> HTTPResponse {
        var response: HTTPResponse = HTTPResponse(url: url, status: status, headers: HTTPHeaders(headers), body: Data("secret".utf8))
        response.timing = HTTPTiming()
        response.timing?.protocolName = "h2"
        return response
    }

    private func lines(for content: RequestContent = .get, _ answer: @escaping @Sendable (HTTPRequest, HTTPRedirectHandler) async throws -> HTTPResponse) async -> [String] {
        let lines: Lines = Lines()
        let log: NetworkLog = NetworkLog(output: { lines.add($0) })
        _ = try? await HTTPExchange.send(Self.request, for: content, over: Transport(answer: answer), log: log)
        return lines.all.map({ $0.replacingOccurrences(of: "[0-9]+ ms", with: "TIME", options: .regularExpression) })
    }

    @Test func aRequestAndItsAnswerAreShown() async {
        let response: HTTPResponse = answer(200, ["Content-Type": "text/html", "Set-Cookie": "login=secret"])
        #expect(await lines({ _, _ in response }) == [
            "#1 POST https://network-log.test/a?token=…&b=… 6 bytes [Accept: */*, Cookie, Sec-Fetch-Site: same-origin]",
            "#1 200 h2 text/html 6 bytes TIME",
        ])
    }

    @Test func aChallengeShowsItsSchemeOnly() async {
        let response: HTTPResponse = answer(401, ["WWW-Authenticate": "PrivateToken challenge=secret, token-key=secret"])
        #expect(await lines({ _, _ in response }).last == "#1 401 h2 6 bytes, asks for PrivateToken TIME")
    }

    @Test(arguments: [(RedirectMode.follow, ""), (.manual, " (not followed)")])
    func everyRedirectIsShown(mode: RedirectMode, end: String) async throws {
        var content: RequestContent = .get
        content.modes.redirect = mode
        let target: URL = try #require(URL(string: "https://network-log.test/b?key=secret"))
        let response: HTTPResponse = answer(200, at: target)
        let found: [String] = await lines(for: content, { request, onRedirect in
            _ = await onRedirect(HTTPRedirect(source: request.url, headers: HTTPHeaders(), next: HTTPRequest(method: "GET", url: target, headers: HTTPHeaders(), body: nil)))
            return response
        })
        #expect(found.count == 3)
        #expect(found[1] == "#1 redirect to GET https://network-log.test/b?key=…\(end)")
    }

    @Test(arguments: [(URLError(.cancelled), "#1 cancelled TIME"), (CancellationError(), "#1 cancelled TIME"), (URLError(.timedOut), "#1 failed with NSURLErrorDomain -1001 TIME")] as [(any Error, String)])
    func aFailureIsShown(error: any Error, expected: String) async {
        #expect(await lines({ _, _ in throw error }).last == expected)
    }

    @Test func requestsAtTheSameTimeHaveTheirOwnNumbers() async {
        let lines: Lines = Lines()
        let log: NetworkLog = NetworkLog(output: { lines.add($0) })
        let response: HTTPResponse = answer(200)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<50 {
                group.addTask { _ = try? await HTTPExchange.send(Self.request, for: .get, over: Transport(answer: { _, _ in response }), log: log) }
            }
        }
        let numbers: [Substring] = lines.all.compactMap({ $0.split(separator: " ").first })
        #expect(numbers.count == 100)
        #expect(Set(numbers) == Set((1...50).map({ Substring("#\($0)") })))
    }

    @Test func secretsStayOut() async {
        let response: HTTPResponse = answer(200, ["Set-Cookie": "a=secret", "Location": "https://x.test/?secret", "WWW-Authenticate": "PrivateToken secret"])
        #expect(await !lines({ _, _ in response }).joined().contains("secret"))
    }

    @Test func requestsAreNotLoggedByDefault() {
        #expect(NetworkLog.ifEnabled == nil)
    }
}
