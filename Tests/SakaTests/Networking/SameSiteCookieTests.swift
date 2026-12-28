import Testing

@testable import Engine

@Suite struct SameSiteCookieTests {
    private static let address: WebURL = WebURL("https://app.example.com/")
    private static let all: String = "strict=1; lax=1; plain=1; odd=1; none=1"
    private static let own: Site = Site(WebURL("https://login.example.com/"))
    private static let other: Site = Site(WebURL("https://other.com/"))
    private static let plain: Site = Site(WebURL("http://app.example.com/"))

    private func filledJar() async -> CookieJar {
        let jar: CookieJar = CookieJar()
        await jar.receive("strict=1; SameSite=STRICT, lax=1; samesite=lax, plain=1, odd=1; SameSite=odd, none=1; SameSite=None", from: Self.address, by: .user)
        return jar
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.8.3
    @Test(arguments: [
        (.user, "POST", all), (.page(own), "GET", all), (.page(own), "POST", all), (.navigation(by: own), "POST", all),
        (.navigation(by: other), "GET", "lax=1; plain=1; odd=1; none=1"), (.navigation(by: nil), "HEAD", "lax=1; plain=1; odd=1; none=1"),
        (.navigation(by: other), "POST", "plain=1; odd=1; none=1"), (.navigation(by: other), "DELETE", "plain=1; odd=1; none=1"),
        (.page(other), "GET", "plain=1; odd=1; none=1"), (.page(nil), "GET", "plain=1; odd=1; none=1"), (.page(other), "POST", "plain=1; odd=1; none=1"),
        (.navigation(by: plain), "GET", "lax=1; plain=1; odd=1; none=1"), (.page(plain), "GET", "plain=1; odd=1; none=1"),
    ] as [(RequestInitiator, String, String)])
    func theInitiatorDecidesWhatIsSent(initiator: RequestInitiator, method: String, expected: String) async {
        #expect(await filledJar().header(for: Self.address, method: method, by: initiator) == expected)
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.7 step 18
    @Test(arguments: [(.user, true), (.page(own), true), (.navigation(by: other), true), (.page(other), false), (.page(nil), false)] as [(RequestInitiator, Bool)])
    func anEmbeddedAnswerOfAnotherSiteStoresOnlyOpenCookies(initiator: RequestInitiator, isStored: Bool) async {
        let jar: CookieJar = CookieJar()
        await jar.receive("strict=1; SameSite=Strict, lax=1; SameSite=Lax, plain=1, none=1; SameSite=None", from: Self.address, by: initiator)

        #expect(await jar.header(for: Self.address, method: "GET", by: .user) == (isStored ? "strict=1; lax=1; plain=1; none=1" : "plain=1; none=1"))
    }

    @Test func anEmbeddedAnswerCannotReplaceOrDeleteAProtectedCookie() async {
        let jar: CookieJar = await filledJar()
        await jar.receive("strict=evil; SameSite=Strict, lax=; Max-Age=0; SameSite=Lax", from: Self.address, by: .page(Self.other))

        #expect(await jar.header(for: Self.address, method: "GET", by: .user) == Self.all)
    }

    @Test func aScriptInAFrameOfAnotherSiteHasOnlyOpenCookies() async {
        let jar: CookieJar = await filledJar()
        #expect(await jar.scriptCookies(for: Self.address, by: .page(Self.own)) == Self.all)
        #expect(await jar.scriptCookies(for: Self.address, by: .page(nil)) == "plain=1; odd=1; none=1")

        await jar.receiveFromScript("made=1; SameSite=Lax", page: Self.address, by: .page(nil))
        await jar.receiveFromScript("free=1; SameSite=None", page: Self.address, by: .page(nil))
        #expect(await jar.header(for: Self.address, method: "GET", by: .user) == Self.all + "; free=1")
    }
}
