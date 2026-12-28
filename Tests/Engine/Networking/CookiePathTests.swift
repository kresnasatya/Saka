import Testing

@testable import Engine
@testable import TestSupport

@Suite struct CookiePathTests {
    private static func address(_ path: String, scheme: String = "https") -> WebURL {
        return WebURL("\(scheme)://example.test\(path)")
    }

    private static func sent(by jar: CookieJar, to path: String) async -> String? {
        return await jar.header(for: address(path), method: "GET", by: .user)
    }

    // MARK: - Where a cookie is sent

    // RFC 6265 §5.1.4 "path-matches"
    @Test(arguments: [
        ("/cors", "/cors", true), ("/cors", "/cors/a", true), ("/cors", "/cors?x=1", true), ("/cors", "/page", false), ("/cors", "/", false),
        ("/cors", "/corsair", false), ("/cors", "/page/cors", false), ("/cors", "/page?next=/cors", false),
        ("/cors/", "/cors/", true), ("/cors/", "/cors/a", true), ("/cors/", "/cors", false),
        ("/Cors", "/Cors/a", true), ("/Cors", "/cors/a", false), ("/", "/", true), ("/", "/any/page", true),
    ])
    func aCookieIsSentOnlyBelowItsPath(path: String, request: String, isSent: Bool) async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=1; Path=\(path)", from: Self.address("/start/page"))

        #expect(await Self.sent(by: jar, to: request) == (isSent ? "a=1" : nil))
        #expect(await jar.scriptCookies(for: Self.address(request)) == (isSent ? "a=1" : ""))
    }

    // RFC 6265 §5.1.4 "default-path" and §5.2.4
    @Test(arguments: ["a=1", "a=1; Path", "a=1; Path=", "a=1; Path=docs", "a=1; Path=/other; Path="])
    func aCookieWithoutAUsablePathGetsTheFolderOfItsAddress(setCookie: String) async {
        let jar: CookieJar = CookieJar()
        await jar.receive(setCookie, from: Self.address("/docs/en/page?back=/x/y"))

        #expect(await Self.sent(by: jar, to: "/docs/en") == "a=1")
        #expect(await Self.sent(by: jar, to: "/docs/en/other") == "a=1")
        #expect(await Self.sent(by: jar, to: "/docs") == nil)
        #expect(await Self.sent(by: jar, to: "/other") == nil)
    }

    @Test(arguments: ["", "/", "/page", "/page?back=/x/y", "?back=/x/y"])
    func aCookieFromTheTopFolderIsSentEverywhere(source: String) async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=1", from: Self.address(source))

        #expect(await Self.sent(by: jar, to: "/any/page") == "a=1")
    }

    @Test func theLastPathCounts() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=1; Path=/one; Path=/two", from: Self.address("/"))

        #expect(await Self.sent(by: jar, to: "/one") == nil)
        #expect(await Self.sent(by: jar, to: "/two") == "a=1")
    }

    // MARK: - Cookies with the same name

    // RFC 6265 §5.3 step 11 and §5.4 step 2
    @Test func eachPathKeepsItsOwnCookieAndTheLongerPathComesFirst() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=top; Path=/, b=top; Path=/, a=admin; Path=/admin", from: Self.address("/"))

        #expect(await Self.sent(by: jar, to: "/") == "a=top; b=top")
        #expect(await Self.sent(by: jar, to: "/admin") == "a=admin; a=top; b=top")
        #expect(await jar.scriptCookies(for: Self.address("/admin")) == "a=admin; a=top; b=top")
    }

    @Test func aCookieReplacesOrDeletesOnlyTheOneOfItsPath() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=top; Path=/, b=top; Path=/, a=admin; Path=/admin", from: Self.address("/"))

        await jar.receive("a=new; Path=/", from: Self.address("/admin/page"))
        #expect(await Self.sent(by: jar, to: "/admin") == "a=admin; a=new; b=top")

        await jar.receive("a=; Path=/admin; Max-Age=0", from: Self.address("/"))
        #expect(await Self.sent(by: jar, to: "/admin") == "a=new; b=top")
    }

    // MARK: - Protected cookies

    // RFC 6265 §5.3 step 11.2
    @Test func aScriptCannotReplaceAnHTTPOnlyCookieOnItsPath() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=top; Path=/, a=admin; Path=/admin; HttpOnly", from: Self.address("/"))

        await jar.receiveFromScript("a=evil; Path=/admin", page: Self.address("/"))
        await jar.receiveFromScript("a=evil", page: Self.address("/admin/page"))
        #expect(await Self.sent(by: jar, to: "/admin") == "a=admin; a=top")

        await jar.receiveFromScript("a=script; Path=/", page: Self.address("/admin/page"))
        #expect(await Self.sent(by: jar, to: "/admin") == "a=admin; a=script")
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.7 step 16
    @Test(arguments: [("/login", false), ("/login/en", false), ("/", true), ("/foo", true), ("/loginx", true)])
    func aPlainPageCannotHideASecureCookieBelowItsPath(path: String, isStored: Bool) async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=good; Path=/login; Secure", from: Self.address("/"))

        await jar.receive("a=plain; Path=\(path)", from: Self.address("/", scheme: "http"))

        #expect(await Self.sent(by: jar, to: path)?.contains("a=plain") ?? false == isStored)
        #expect(await Self.sent(by: jar, to: "/login")?.hasPrefix("a=good") == true)
    }
}
