import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct FetchMetadataTests {
    private static let page: WebURL = WebURL("https://app.example.com/page")
    private static let site: Site = Site(page)
    private static let origin: DocumentOrigin = DocumentOrigin(address: page, owner: DocumentID(raw: 1))

    private func modes(
        by initiator: RequestInitiator = .page(site), from origin: DocumentOrigin? = origin, for destination: RequestDestination = .empty
    ) -> RequestModes {
        return RequestModes(credentials: .include, initiator: initiator, access: destination.mode, origin: origin, destination: destination)
    }

    private func headers(_ modes: RequestModes, to addresses: String...) -> HTTPHeaders {
        var headers: HTTPHeaders = HTTPHeaders()
        for (index, address) in addresses.enumerated() {
            if index == 0 {
                FetchMetadata.set(on: &headers, for: modes, to: WebURL(address))
            } else {
                FetchMetadata.update(on: &headers, for: modes, redirectedTo: WebURL(address))
            }
        }
        return headers
    }

    private func site(_ headers: HTTPHeaders) -> String? {
        return headers["Sec-Fetch-Site"]
    }

    // MARK: - Destination and mode

    // Fetch Metadata §2.1 and §2.2, Fetch §4 for `Accept`
    @Test(arguments: [
        (.document, "document", "navigate", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"),
        (.iframe, "iframe", "navigate", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"),
        (.style, "style", "no-cors", "text/css,*/*;q=0.1"),
        (.script, "script", "no-cors", "*/*"),
        (.image, "image", "no-cors", "image/png,image/svg+xml,image/*;q=0.8,*/*;q=0.5"),
        (.worker, "worker", "same-origin", "*/*"),
        (.empty, "empty", "cors", "*/*"),
    ] as [(RequestDestination, String, String, String)])
    func everyDestinationSaysWhatItIs(destination: RequestDestination, dest: String, mode: String, accept: String) {
        let headers: HTTPHeaders = headers(modes(for: destination), to: "https://app.example.com/x")
        #expect(headers["Sec-Fetch-Dest"] == dest)
        #expect(headers["Sec-Fetch-Mode"] == mode)
        #expect(destination.accept == accept)
    }

    @Test(arguments: [(.cors, "cors"), (.noCORS, "no-cors"), (.sameOrigin, "same-origin"), (.navigate, "navigate")] as [(RequestMode, String)])
    func theModeIsTheOneOfTheRequest(mode: RequestMode, expected: String) {
        var modes: RequestModes = modes()
        modes.access = mode
        #expect(headers(modes, to: "https://app.example.com/x")["Sec-Fetch-Mode"] == expected)
    }

    // MARK: - Site

    // Fetch Metadata §2.3
    @Test(arguments: [
        ("https://app.example.com/other", "same-origin"), ("https://APP.example.com:443/", "same-origin"), ("https://app.example.com:8443/", "same-site"),
        ("https://login.example.com/", "same-site"), ("https://example.com/", "same-site"), ("https://example.org/", "cross-site"),
        ("http://localhost/", "cross-site"),
    ])
    func theAddressIsComparedWithThePageThatAsks(address: String, expected: String) {
        #expect(site(headers(modes(), to: address)) == expected)
    }

    @Test func theOriginDecidesAndNotTheSiteForCookies() {
        let embedded: RequestInitiator = .embedded(in: Site(WebURL("https://top.example.org/")))
        #expect(site(headers(modes(by: embedded), to: "https://app.example.com/x")) == "same-origin")
        #expect(site(headers(modes(by: embedded), to: "https://top.example.org/x")) == "cross-site")
    }

    @Test func onlyTheUserHasNoSite() {
        #expect(site(headers(modes(by: .user, from: nil), to: "https://app.example.com/")) == "none")
        for initiator: RequestInitiator in [.page(nil), .page(Self.site), .navigation(by: nil), .navigation(by: Self.site), .embedded(in: Self.site)] {
            #expect(site(headers(modes(by: initiator, from: nil), to: "https://app.example.com/")) == "cross-site")
        }
    }

    @Test func anOpaqueOriginIsAlwaysCrossSite() {
        let origin: DocumentOrigin = .opaque(owner: DocumentID(raw: 1))
        #expect(site(headers(modes(from: origin), to: "https://app.example.com/")) == "cross-site")
    }

    @Test func aFileIsOfNoSite() {
        let origin: DocumentOrigin = DocumentOrigin(address: WebURL("file:///tmp/a.html"), owner: DocumentID(raw: 1))
        #expect(site(headers(modes(from: origin), to: "http://localhost/")) == "cross-site")
    }

    // MARK: - Trust

    @Test(arguments: [
        ("http://app.example.com/", false), ("http://192.168.0.1/", false), ("http://localhost:8080/", true), ("http://127.0.0.1/", true), ("http://[::1]:80/", true),
    ])
    func onlyTrustworthyAddressesHearIt(address: String, isTold: Bool) {
        for modes: RequestModes in [modes(), modes(by: .user, from: nil, for: .document)] {
            let headers: HTTPHeaders = headers(modes, to: address)
            #expect(["Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site"].map({ headers[$0] != nil }) == [isTold, isTold, isTold])
        }
    }

    @Test(arguments: [("http://app.example.com/", nil), ("https://app.example.com/", "same-origin")] as [(String, String?)])
    func aRequestCarriesThem(address: String, expected: String?) async throws {
        let content: RequestContent = .get(.style, by: .page(Self.site), from: Self.origin)
        let request: HTTPRequest = try await WebURL(address).makeHTTPRequest(content, referrer: nil)
        #expect(site(request.headers) == expected)
        #expect(request.headers["Accept"] == "text/css,*/*;q=0.1")
        #expect(content.isCacheable)
    }

    // MARK: - Redirects

    // Fetch Metadata §4.1
    @Test func aRedirectOnlyMakesTheSiteWorse() {
        let own: String = "https://app.example.com/", sibling: String = "https://login.example.com/", other: String = "https://example.org/"
        #expect(site(headers(modes(), to: own, own)) == "same-origin")
        #expect(site(headers(modes(), to: own, sibling)) == "same-site")
        #expect(site(headers(modes(), to: own, sibling, own)) == "same-site")
        #expect(site(headers(modes(), to: own, sibling, other)) == "cross-site")
        #expect(site(headers(modes(), to: own, sibling, other, own)) == "cross-site")
        #expect(site(headers(modes(), to: other, own)) == "cross-site")
    }

    @Test func aTypedAddressStaysWithoutASite() {
        let user: RequestModes = modes(by: .user, from: nil, for: .document)
        #expect(site(headers(user, to: "https://sho.rt/", "https://example.org/")) == "none")
        #expect(site(headers(user, to: "http://sho.rt/", "https://example.org/")) == "none")
    }

    @Test func plainHTTPRemovesTheHeadersAndIsNotForgotten() {
        let left: HTTPHeaders = headers(modes(), to: "https://app.example.com/", "http://app.example.com/")
        #expect(left.values.isEmpty)
        #expect(site(headers(modes(), to: "https://app.example.com/", "http://app.example.com/", "https://app.example.com/")) == "cross-site")
    }

    @Test func aRedirectKeepsTheDestinationAndTheMode() {
        let headers: HTTPHeaders = headers(modes(for: .image), to: "http://example.org/", "https://example.org/")
        #expect(headers["Sec-Fetch-Dest"] == "image")
        #expect(headers["Sec-Fetch-Mode"] == "no-cors")
    }
}
