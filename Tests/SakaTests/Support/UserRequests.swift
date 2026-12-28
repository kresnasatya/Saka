import Foundation

@testable import Engine

// MARK: - Requests of the user

extension RequestContent {
    static let get: RequestContent = .get(by: .user)
}

extension WebURL {
    func request(bypassingCache: Bool = false) async throws -> (url: WebURL, status: Int, headers: [String: String], content: String) {
        return try await request(content: .get, bypassingCache: bypassingCache)
    }

    func requestRawBytes() async throws -> (status: Int, headers: [String: String], data: Data, addresses: [WebURL]) {
        return try await requestRawBytes(by: .user)
    }
}

extension CookieJar {
    func receive(_ setCookie: String, from url: WebURL) {
        receive(setCookie, from: url, by: .user)
    }

    func receiveFromScript(_ cookie: String, page url: WebURL) {
        receiveFromScript(cookie, page: url, by: .user)
    }

    func scriptCookies(for url: WebURL) -> String {
        return scriptCookies(for: url, by: .user)
    }
}

extension HTTPExchange {
    static func send(_ request: HTTPRequest, over transport: any HTTPTransport) async throws -> HTTPResponse {
        return try await send(request, for: .get, over: transport)
    }
}

extension RedirectFollower {
    static func follow(_ redirect: HTTPRedirect) async -> HTTPRequest? {
        return await follow(redirect, for: .get)
    }
}
