import Testing

@testable import Engine

@Suite struct PublicSuffixListTests {
    @Test(arguments: [
        ("example.com", "example.com"), ("app.example.com", "example.com"), ("a.b.example.com", "example.com"), ("APP.Example.COM", "example.com"),
        ("toko.co.id", "toko.co.id"), ("app.toko.co.id", "toko.co.id"), ("toko.id", "toko.id"),
        ("me.github.io", "me.github.io"), ("www.me.github.io", "me.github.io"), ("www.github.com", "github.com"),
    ])
    func aHostBelongsToOneLabelMoreThanItsSuffix(host: String, expected: String) {
        #expect(PublicSuffixList.registrableDomain(of: host) == expected)
    }

    @Test(arguments: ["com", "COM", "id", "co.id", "github.io", "k12.ak.us"])
    func aSuffixBelongsToNobody(host: String) {
        #expect(PublicSuffixList.registrableDomain(of: host) == nil)
    }

    // "*.ck" and "!www.ck", "*.kobe.jp" and "!city.kobe.jp"
    @Test(arguments: [
        ("ck", nil), ("shop.ck", nil), ("my.shop.ck", "my.shop.ck"), ("a.my.shop.ck", "my.shop.ck"), ("www.ck", "www.ck"), ("a.www.ck", "www.ck"),
        ("kobe.jp", "kobe.jp"), ("c.kobe.jp", nil), ("b.c.kobe.jp", "b.c.kobe.jp"), ("a.b.c.kobe.jp", "b.c.kobe.jp"),
        ("city.kobe.jp", "city.kobe.jp"), ("www.city.kobe.jp", "city.kobe.jp"),
    ] as [(String, String?)])
    func starsAndExceptionsAreFollowed(host: String, expected: String?) {
        #expect(PublicSuffixList.registrableDomain(of: host) == expected)
    }

    @Test(arguments: [
        ("www.食狮.公司.cn", "xn--85x722f.xn--55qx5d.cn"), ("www.xn--85x722f.xn--55qx5d.cn", "xn--85x722f.xn--55qx5d.cn"),
        ("公司.cn", nil), ("xn--55qx5d.cn", nil),
    ] as [(String, String?)])
    func namesOutsideASCIIAreComparedInTheirASCIIForm(host: String, expected: String?) {
        #expect(PublicSuffixList.registrableDomain(of: host) == expected)
    }

    @Test(arguments: [("page.test", "page.test"), ("a.b.page.test", "page.test"), ("test", nil), ("localhost", nil), ("app.localhost", "app.localhost")] as [(String, String?)])
    func theLastLabelIsTheSuffixWhenNoRuleMatches(host: String, expected: String?) {
        #expect(PublicSuffixList.registrableDomain(of: host) == expected)
    }

    @Test(arguments: ["", ".", ".com", ".example.com", "example.com.", "a..com", "127.0.0.1", "[::1]"])
    func whatIsNotADomainNameHasNoOwner(host: String) {
        #expect(PublicSuffixList.registrableDomain(of: host) == nil)
    }
}
