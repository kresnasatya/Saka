import Testing

@testable import Engine
@testable import TestSupport

@Suite struct PreferredLanguagesTests {
    // RFC 9110 §12.5.4 and §12.4.2
    @Test(arguments: [
        (["en-ID"], "en-ID"), (["en-ID", "id-ID"], "en-ID,id-ID;q=0.9"),
        (["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l"], "a,b;q=0.9,c;q=0.8,d;q=0.7,e;q=0.6,f;q=0.5,g;q=0.4,h;q=0.3,i;q=0.2,j;q=0.1,k;q=0.1,l;q=0.1"),
    ])
    func theFirstLanguageIsWantedMost(tags: [String], expected: String) {
        #expect(PreferredLanguages.header(for: tags) == expected)
    }

    @Test func thereIsAlwaysALanguage() {
        #expect(!PreferredLanguages.tags.isEmpty)
        #expect(PreferredLanguages.tags.allSatisfy({ !$0.isEmpty && !$0.contains(",") && !$0.contains("_") }))
    }

    @Test func requestsAskForThem() async throws {
        let request: HTTPRequest = try await WebURL("https://languages.test/").makeHTTPRequest(.get, referrer: nil)
        #expect(request.headers["Accept-Language"] == PreferredLanguages.header(for: PreferredLanguages.tags))
    }

    @Test func aScriptCanAskForAnother() async throws {
        let content: RequestContent = RequestContent(method: "GET", headers: HTTPHeaders(["Accept-Language": "fr"]), body: nil, modes: RequestModes(credentials: .include, initiator: .user))
        let request: HTTPRequest = try await WebURL("https://languages.test/").makeHTTPRequest(content, referrer: nil)
        #expect(request.headers["Accept-Language"] == "fr")
    }
}
