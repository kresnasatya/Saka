import Foundation
import Testing

@testable import Engine

@Suite struct UserAgentTests {
    // RFC 9110 §10.1.5: products are listed in decreasing order of significance.
    @Test(arguments: ["GET", "POST"])
    func requestsNameSakaBeforeTheCompatibilityProducts(method: String) async throws {
        let content: RequestContent = RequestContent(payload: method == "POST" ? "a=1" : nil, by: .user)
        let request: HTTPRequest = try await WebURL("https://user-agent.test/").makeHTTPRequest(content, referrer: nil)
        let products: [Substring] = try #require(request.headers["User-Agent"]).split(separator: " ")

        let saka: Int = try #require(products.firstIndex(of: "Saka/0.1"))
        let webKit: Int = try #require(products.firstIndex(where: { $0.hasPrefix("AppleWebKit/") }))
        #expect(request.method == method)
        #expect(saka < webKit)
        #expect(products.last?.hasPrefix("Safari/") == true)
    }
}
