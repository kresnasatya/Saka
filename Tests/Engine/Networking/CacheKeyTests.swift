import Testing

@testable import Engine

@Suite struct CacheKeyTests {
    private static let image: WebURL = WebURL("https://cdn.example/a.png")
    private static let one: Site = Site(WebURL("https://one.example/"))
    private static let two: Site = Site(WebURL("https://two.example/"))

    // Fetch §2.8 "determine the HTTP cache partition"
    @Test(arguments: [
        (.user, Site(image)), (.navigation(by: one), Site(image)), (.navigation(by: nil), Site(image)),
        (.page(one), one), (.embedded(in: two), two), (.page(nil), nil),
    ] as [(RequestInitiator, Site?)])
    func thePartitionIsTheSiteOfTheAddressBar(initiator: RequestInitiator, expected: Site?) {
        #expect(CacheKey(Self.image, by: initiator)?.partition == expected)
    }

    @Test func anEmbeddedPageOfTheSameSiteIsKeptApart() {
        let own: WebURL = WebURL("https://one.example/a.png")
        #expect(CacheKey(own, by: .embedded(in: Self.one)) != CacheKey(own, by: .page(Self.one)))
    }
}
