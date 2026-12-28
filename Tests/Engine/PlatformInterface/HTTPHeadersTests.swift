import Testing

@testable import Engine

@Suite struct HTTPHeadersTests {
    /// RFC 9110 §5.1: field names are case-insensitive.
    @Test func lookupIgnoresCase() {
        let headers: HTTPHeaders = HTTPHeaders(["Set-Cookie": "a=1"])

        #expect(headers["set-cookie"] == "a=1")
        #expect(headers["SET-COOKIE"] == "a=1")
        #expect(headers["Cookie"] == nil)
    }

    @Test func settingANameInAnotherCaseReplacesTheField() {
        var headers: HTTPHeaders = HTTPHeaders(["User-Agent": "Saka"])

        headers["user-agent"] = "Other"

        #expect(headers.values.count == 1)
        #expect(headers["User-Agent"] == "Other")
    }

    @Test func settingNilRemovesTheField() {
        var headers: HTTPHeaders = HTTPHeaders(["Cookie": "a=1"])

        headers["cookie"] = nil

        #expect(headers.values.isEmpty)
    }

    @Test func namesKeepTheirSpellingUnlessLowercaseIsAsked() {
        let headers: HTTPHeaders = HTTPHeaders(["Content-Type": "text/html"])

        #expect(headers.values == ["Content-Type": "text/html"])
        #expect(headers.lowercased == ["content-type": "text/html"])
    }
}
