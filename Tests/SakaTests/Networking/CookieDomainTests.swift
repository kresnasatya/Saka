import Testing

@testable import Engine
@testable import TestSupport

@Suite struct CookieDomainTests {
    private static func address(_ host: String, scheme: String = "https") -> WebURL {
        return WebURL("\(scheme)://\(host)/")
    }

    private static func sent(by jar: CookieJar, to host: String) async -> String? {
        return await jar.header(for: address(host), method: "GET", by: .user)
    }

    // MARK: - Where a cookie is sent

    // RFC 6265 §5.1.3 and §5.4 step 1
    @Test(arguments: ["Domain=example.com", "Domain=.example.com", "domain=EXAMPLE.com", "Domain=other.com; Domain=example.com"])
    func aCookieForADomainReachesItsSubdomains(attribute: String) async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=1; \(attribute)", from: Self.address("login.example.com"))

        for host: String in ["login.example.com", "example.com", "app.example.com", "a.b.example.com", "APP.example.com"] {
            #expect(await Self.sent(by: jar, to: host) == "a=1", "\(host)")
            #expect(await jar.scriptCookies(for: Self.address(host)) == "a=1", "\(host)")
        }
        for host: String in ["notexample.com", "example.com.other.com", "com", "other.com"] {
            #expect(await Self.sent(by: jar, to: host) == nil, "\(host)")
        }
    }

    @Test(arguments: ["a=1", "a=1; Domain", "a=1; Domain=", "a=1; Domain=.", "a=1; Domain=example.com; Domain="])
    func aCookieWithoutADomainStaysWithItsHost(setCookie: String) async {
        let jar: CookieJar = CookieJar()
        await jar.receive(setCookie, from: Self.address("login.example.com"))

        #expect(await Self.sent(by: jar, to: "login.example.com") == "a=1")
        for host: String in ["example.com", "app.example.com", "a.login.example.com"] {
            #expect(await Self.sent(by: jar, to: host) == nil, "\(host)")
        }
    }

    @Test func aCookieForAMiddleDomainStaysBelowIt() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=1; Domain=eu.example.com", from: Self.address("login.eu.example.com"))

        #expect(await Self.sent(by: jar, to: "app.eu.example.com") == "a=1")
        #expect(await Self.sent(by: jar, to: "example.com") == nil)
        #expect(await Self.sent(by: jar, to: "app.us.example.com") == nil)
    }

    // MARK: - What is refused

    // RFC 6265 §5.3 steps 5 and 6
    @Test(arguments: [
        ("login.example.com", "other.com"), ("login.example.com", "app.example.com"), ("example.com", "login.example.com"), ("example.com", "ample.com"),
        ("login.example.com", "com"), ("toko.co.id", "co.id"), ("me.github.io", "github.io"), ("app.localhost", "localhost"), ("login.example.com", "..example.com"),
        ("127.0.0.1", "0.0.1"), ("127.0.0.1", "1"),
    ])
    func aCookieForADomainThatIsNotItsOwnIsIgnored(host: String, domain: String) async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=1; Domain=\(domain)", from: Self.address(host))
        await jar.receiveFromScript("b=1; Domain=\(domain)", page: Self.address(host))

        #expect(await Self.sent(by: jar, to: host) == nil)
        #expect(await Self.sent(by: jar, to: domain) == nil)
    }

    @Test(arguments: ["github.io", "localhost", "127.0.0.1", "[::1]"])
    func aHostThatOwnsNoDomainCanStillNameItself(host: String) async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=1; Domain=\(host)", from: Self.address(host))

        #expect(await Self.sent(by: jar, to: host) == "a=1")
        #expect(await Self.sent(by: jar, to: "me.\(host)") == nil)
    }

    // MARK: - Cookies with the same name

    // draft-ietf-httpbis-rfc6265bis-22 §5.7 step 23
    @Test func aCookieOfTheHostAndOneOfTheDomainLiveSideBySide() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=host", from: Self.address("example.com"))
        await jar.receive("a=domain; Domain=example.com", from: Self.address("example.com"))
        #expect(await Self.sent(by: jar, to: "example.com") == "a=host; a=domain")
        #expect(await Self.sent(by: jar, to: "app.example.com") == "a=domain")

        await jar.receive("a=; Domain=example.com; Max-Age=0", from: Self.address("app.example.com"))
        #expect(await Self.sent(by: jar, to: "example.com") == "a=host")
        #expect(await Self.sent(by: jar, to: "app.example.com") == nil)
    }

    @Test func cookiesOfSeveralHostsAreSentOldestFirst() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=1; Domain=example.com", from: Self.address("login.example.com"))
        await jar.receive("b=2", from: Self.address("app.example.com"))
        await jar.receive("c=3; Domain=example.com", from: Self.address("example.com"))
        await jar.receive("a=4; Domain=example.com", from: Self.address("app.example.com"))

        #expect(await Self.sent(by: jar, to: "app.example.com") == "a=4; b=2; c=3")
    }

    // MARK: - SameSite

    // draft-ietf-httpbis-rfc6265bis-22 §5.2
    @Test(arguments: [
        ("login.example.com", "app.example.com", true), ("example.com", "app.example.com", true), ("a.b.example.com", "app.example.com", true), ("LOGIN.Example.com", "app.example.com", true),
        ("other.com", "app.example.com", false), ("notexample.com", "app.example.com", false), ("jahat.co.id", "toko.co.id", false), ("you.github.io", "me.github.io", false),
        ("127.0.0.1", "127.0.0.1", true), ("127.0.0.2", "127.0.0.1", false), ("localhost", "localhost", true),
    ])
    func aFormFromTheSameSiteBringsLaxCookies(source: String, target: String, isSameSite: Bool) async {
        let jar: CookieJar = CookieJar()
        let initiator: RequestInitiator = .navigation(by: Site(Self.address(source)))
        await jar.receive("a=1; SameSite=Lax, b=2", from: Self.address(target))

        #expect(await jar.header(for: Self.address(target), method: "POST", by: initiator) == (isSameSite ? "a=1; b=2" : "b=2"))
        #expect(await jar.header(for: Self.address(target), method: "GET", by: initiator) == "a=1; b=2")
    }

    // MARK: - Protected cookies

    @Test func aScriptOnAnotherSubdomainCannotReplaceAnHTTPOnlyCookie() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=good; Domain=example.com; HttpOnly", from: Self.address("login.example.com"))

        await jar.receiveFromScript("a=evil; Domain=example.com", page: Self.address("app.example.com"))

        #expect(await Self.sent(by: jar, to: "app.example.com") == "a=good")
        #expect(await jar.scriptCookies(for: Self.address("app.example.com")) == "")
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.7 step 16
    @Test(arguments: [
        ("; Domain=example.com", "", false), ("; Domain=example.com", "; Domain=example.com", false), ("", "; Domain=example.com", false), ("", "", true),
    ])
    func aPlainSubdomainCannotHideASecureCookie(secureDomain: String, plainDomain: String, isStored: Bool) async {
        let jar: CookieJar = CookieJar()
        await jar.receive("a=good; Secure\(secureDomain)", from: Self.address("login.example.com"))

        await jar.receive("a=plain\(plainDomain)", from: Self.address("app.example.com", scheme: "http"))

        #expect(await Self.sent(by: jar, to: "login.example.com") == "a=good")
        #expect(await Self.sent(by: jar, to: "app.example.com")?.contains("a=plain") ?? false == isStored)
    }

    @Test func aCookieForOneHostOnlyMustNotNameADomain() async {
        let jar: CookieJar = CookieJar()
        await jar.receive("__Host-a=1; Secure; Path=/; Domain=example.com", from: Self.address("login.example.com"))
        await jar.receive("__Host-b=1; Secure; Path=/", from: Self.address("login.example.com"))

        #expect(await Self.sent(by: jar, to: "login.example.com") == "__Host-b=1")
        #expect(await Self.sent(by: jar, to: "app.example.com") == nil)
    }
}
