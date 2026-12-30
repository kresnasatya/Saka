import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
struct ResponseCacheTests {
    private static let stranger: RequestInitiator = .page(Site(WebURL("https://other.example/")))
    private static let fresh: [String: String] = ["Cache-Control": "max-age=600"]
    private static let kinds: [[String: String]] = [
        fresh, ["Cache-Control": "private, max-age=600"], ["Cache-Control": "no-cache"], ["Cache-Control": "no-store"],
        ["Last-Modified": "Wed, 21 Oct 2015 07:28:00 GMT"], [:],
    ]

    // MARK: - Other sites

    @Test(arguments: kinds, [false, true])
    func whatAnotherSiteLoadedIsNotShownToTheUser(headers: [String: String], isImage: Bool) async throws {
        try await open(headers) { address, server in
            try await load(address, isImage: isImage, by: Self.stranger)
            try await load(address, isImage: isImage, by: .user)
            #expect(server.cookies.map({ $0?.contains("login") ?? false }) == [false, true])
        }
    }

    // Fetch §2.8 "determine the HTTP cache partition"
    @Test(arguments: [false, true])
    func everySiteInTheAddressBarHasItsOwnAnswers(isImage: Bool) async throws {
        try await open(Self.fresh) { address, server in
            let third: RequestInitiator = .page(Site(WebURL("https://third.example/")))
            for initiator: RequestInitiator in [Self.stranger, third, Self.stranger, third] {
                try await load(address, isImage: isImage, by: initiator)
            }
            #expect(server.requests.count == 2)
        }
    }

    // MARK: - Reloading

    @Test(arguments: [(200, "no-store"), (404, "max-age=600")])
    func anAnswerThatCannotBeKeptReplacesTheOldOne(status: Int, cacheControl: String) async throws {
        try await open(Self.fresh) { address, server in
            try await load(address, by: .user)
            server.setReply(.answer(status: status, headers: ["Cache-Control": cacheControl], body: "new"))
            _ = try await address.request(content: .get(by: .user), bypassingCache: true)
            #expect(try await address.request(content: .get(by: .user)).content == "new")
            #expect(server.requests.count == 3)
        }
    }

    @Test(arguments: kinds)
    func aReloadAsksTheServerAgain(headers: [String: String]) async throws {
        try await open(headers) { address, server in
            try await load(address, by: .user)
            _ = try await address.request(content: .get(by: .user), bypassingCache: true)
            #expect(server.requests.count == 2)
        }
    }

    // MARK: - What may be used again

    @Test(arguments: [false, true])
    func aFreshAnswerIsUsedAgain(isImage: Bool) async throws {
        try await open(Self.fresh) { address, server in
            try await load(address, isImage: isImage, by: .user)
            try await load(address, isImage: isImage, by: .user)
            #expect(server.requests.count == 1)
        }
    }

    // RFC 9111 §4.2: without a lifetime from the server, an answer is not known to be fresh.
    @Test(arguments: [
        ["Cache-Control": "no-cache"], ["Cache-Control": "no-store"], [:], ["Cache-Control": "no-cache, max-age=600"],
        ["Cache-Control": "max-age=0"], ["Cache-Control": "max-age=600", "Vary": "Cookie"], ["Cache-Control": "max-age=600", "Vary": "*"], ["Cache-Control": "max-age=600", "Vary": "Sec-Fetch-Site"],
        ["Last-Modified": "Wed, 21 Oct 2015 07:28:00 GMT"],
    ], [false, true])
    func anAnswerWithoutALifetimeIsNotUsedAgain(headers: [String: String], isImage: Bool) async throws {
        try await open(headers) { address, server in
            try await load(address, isImage: isImage, by: .user)
            try await load(address, isImage: isImage, by: .user)
            #expect(server.requests.count == 2)
        }
    }

    @Test func onePageHasOneAnswerForAllItsFragments() async throws {
        try await open(Self.fresh) { address, server in
            try await load(address, by: .user)
            let part: WebURL = address.resolve("#part")
            #expect(try await part.request(content: .get(by: .user)).url.fragment == "part")
            #expect(server.requests.count == 1)
        }
    }

    // RFC 9111 §4.1
    @Test func anAnswerForOneAcceptIsNotUsedForAnother() async throws {
        try await open(["Cache-Control": "max-age=600", "Vary": "Accept"]) { address, server in
            for destination: RequestDestination in [.image, .document, .image, .document] {
                _ = try await address.request(content: RequestContent.get(by: .user).navigating(to: destination))
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            #expect(server.heads.count == 2)
        }
    }

    // MARK: - Helpers

    private func open(_ headers: [String: String], _ check: (WebURL, LocalPageServer) async throws -> Void) async throws {
        let id: String = UUID().uuidString
        let shared: [String: String] = headers.merging(["Content-Type": "text/html"], uniquingKeysWith: { $1 })
        let server: LocalPageServer = try LocalPageServer(reply: .answer(status: 200, headers: shared, body: "<p>x</p>"))
        defer { server.stop() }
        let address: WebURL = WebURL(try await server.start()).resolve("/cache/\(id)/page")
        await CookieJar.shared.receive("login=1; Path=/cache/\(id); SameSite=Lax", from: address, by: .user)
        try await check(address, server)
    }

    private func load(_ address: WebURL, isImage: Bool = false, by initiator: RequestInitiator) async throws {
        if isImage {
            _ = try await address.requestRawBytes(.get(by: initiator))
        } else {
            _ = try await address.request(content: .get(by: initiator))
        }
        try await Task.sleep(nanoseconds: 100_000_000)
    }
}
