import Testing

@testable import Engine

@Suite struct SiteTests {
    // HTML §7.1.1 "same site"
    @Test(arguments: [
        ("https://example.com/", "https://example.com/a?b", true), ("https://login.example.com/", "https://APP.example.com/", true), ("https://example.com/", "https://example.com:8443/", true),
        ("https://example.com/", "http://example.com/", false), ("https://example.com/", "https://other.com/", false), ("https://toko.co.id/", "https://jahat.co.id/", false),
        ("http://127.0.0.1/", "http://127.0.0.1:81/", true), ("http://127.0.0.1/", "http://127.0.0.2/", false), ("http://localhost/", "http://localhost/", true),
    ])
    func addressesOfOneOwnerAndSchemeAreOneSite(one: String, other: String, isSame: Bool) {
        #expect((Site(WebURL(one)) == Site(WebURL(other))) == isSame)
    }
}
