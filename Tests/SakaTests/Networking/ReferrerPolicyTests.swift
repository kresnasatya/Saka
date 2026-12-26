import Testing

@testable import Engine

@Suite(.serialized)
struct ReferrerPolicyTests {
    private static let page: String = "https://a.example/path?q=1#part"

    @Test(arguments: [
        ("", "https://a.example/x", "https://a.example/path?q=1"), ("", "https://b.example/x", "https://a.example/"), ("", "http://b.example/x", nil), ("no-referrer", "https://a.example/x", nil),
        ("no-referrer-when-downgrade", "https://b.example/", "https://a.example/path?q=1"), ("no-referrer-when-downgrade", "http://b.example/", nil), ("same-origin", "https://a.example/x", "https://a.example/path?q=1"),
        ("same-origin", "https://b.example/", nil), ("origin", "http://b.example/", "https://a.example/"), ("strict-origin", "https://a.example/x", "https://a.example/"), ("strict-origin", "http://b.example/", nil),
        ("origin-when-cross-origin", "http://b.example/", "https://a.example/"), ("unsafe-url", "http://b.example/", "https://a.example/path?q=1"), ("nonsense", "https://b.example/", "https://a.example/"),
        ("no-referrer, Same-Origin , later", "https://a.example/", "https://a.example/path?q=1"),
    ] as [(String, String, String?)])
    func aPolicySaysHowMuchIsTold(header: String, target: String, expected: String?) {
        #expect(ReferrerPolicy(header: header).referrer(from: WebURL(Self.page), to: WebURL(target))?.toString() == expected)
    }

    @Test func aPageThatIsNotOnTheWebIsNeverTold() {
        #expect(ReferrerPolicy(header: "unsafe-url").referrer(from: WebURL("about:blank"), to: WebURL("https://b.example/")) == nil)
    }
}
