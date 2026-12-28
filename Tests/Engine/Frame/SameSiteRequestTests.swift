import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// The page is on 127.0.0.1 and the other server on [::1], which are two sites.
@Suite(.serialized)
@MainActor
struct SameSiteRequestTests {
    // The servers have no https, so a cookie with SameSite=None cannot be here.
    nonisolated private static let kinds: [(name: String, attribute: String, age: Double)] = [
        ("strict", "; SameSite=Strict", 0), ("lax", "; SameSite=Lax", 0), ("new", "", 0), ("old", "", 180),
    ]
    nonisolated private static let post: String = "var f = document.createElement('form'); f.method = 'post'; f.action = address; document.body.appendChild(f); f.innerHTML = '<button name=q>x</button>'; f.firstChild.click();"
    nonisolated private static let embeds: [String] = [
        "new Image().src = address;", "fetch(address, { mode: 'no-cors', credentials: 'include' });",
        "var e = document.createElement('iframe'); e.src = address; document.body.appendChild(e);",
        "var e = document.createElement('script'); e.src = address; document.body.appendChild(e);",
        "var e = document.createElement('link'); e.rel = 'stylesheet'; e.href = address; document.head.appendChild(e);",
        "document.body.style.backgroundImage = 'url(' + address + ')';",
        "new Worker(URL.createObjectURL(new Blob([\"fetch('\" + address + \"', { mode: 'no-cors', credentials: 'include' })\"])));",
    ]

    private let id: String = String(UUID().uuidString.prefix(8))

    // MARK: - Another site

    @Test(arguments: ["", "no-referrer"])
    func aLinkFromAnotherSiteBringsAllButStrictCookies(policy: String) async throws {
        try await open(policy: policy) { tab, other in
            #expect(await sent(by: "location.href = address;", in: tab, to: other) == "lax new old")
        }
    }

    @Test(arguments: ["", "no-referrer"])
    func aFormFromAnotherSiteCannotUseTheLogin(policy: String) async throws {
        try await open(policy: policy) { tab, other in
            #expect(await sent(by: Self.post, in: tab, to: other) == "new")
        }
    }

    @Test(arguments: embeds, ["", "no-referrer"])
    func whatAnotherSiteEmbedsCannotUseTheLogin(code: String, policy: String) async throws {
        try await open(policy: policy) { tab, other in
            #expect(await sent(by: code, in: tab, to: other) == "")
            #expect(!cookies(of: other, at: "/s/\(id)").isEmpty)
        }
    }

    @Test func aRedirectAndAReloadStillBelongToTheOtherSite() async throws {
        try await open { tab, other in
            #expect(await sent(by: "location.href = address;", in: tab, to: other, path: "/hop/\(id)") == "lax new old")
            #expect(await ScriptedSite.wait({ tab.url.path == "/landed" && !tab.isLoading }))
            #expect(kinds(in: cookies(of: other, at: "/landed").last) == "lax new old")

            tab.reload()
            #expect(await ScriptedSite.wait({ cookies(of: other, at: "/landed").count == 2 && !tab.isLoading }))
            #expect(kinds(in: cookies(of: other, at: "/landed").last) == "lax new old")
        }
    }

    // MARK: - The same site

    @Test(arguments: embeds + ["location.href = address;", post])
    func aSiteBringsAllItsOwnCookies(code: String) async throws {
        try await open { tab, _ in
            await store(on: tab.url)
            #expect(await sent(by: code, in: tab, to: server) == "strict lax new old")
        }
    }

    @Test func anAddressOfTheUserBringsAllCookies() async throws {
        try await open { tab, other in
            let address: String = try #require(tab.rootFrame.js.evaluate("other"))
            tab.load(WebURL("\(address)/typed/\(id)"))
            #expect(await ScriptedSite.wait({ !cookies(of: other, at: "/typed/\(id)").isEmpty && !tab.isLoading }))
            #expect(kinds(in: cookies(of: other, at: "/typed/\(id)").last) == "strict lax new old")
        }
    }

    // MARK: - Cookies in a frame

    @Test func aFrameOfAnotherSiteCannotSeeOrMakeThem() async throws {
        try await open { tab, other in
            _ = await sent(by: Self.embeds[2], in: tab, to: other)
            #expect(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading }))
            let js: JSRuntime = try #require(tab.allFrames.first(where: { $0 !== tab.rootFrame })?.js)
            #expect(kinds(in: js.evaluate("document.cookie")) == "")

            js.run(script: "test", code: "document.cookie = 'made\(id)=1; Path=/; SameSite=Lax'; document.cookie = 'bare\(id)=1; Path=/';")
            let all: String? = await CookieJar.shared.header(for: WebURL("http://[::1]/"), method: "GET", by: .user)
            #expect(kinds(in: all) == "strict lax new old")
            #expect(all?.contains("made\(id)") == false && all?.contains("bare\(id)") == false)
        }
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.7 step 18
    @Test(arguments: [("new Image().src = address;", false), ("location.href = address;", true)], ["", "; SameSite=Lax"])
    func onlyAnOpenedPageOfAnotherSiteCanStoreThem(step: (code: String, isStored: Bool), attribute: String) async throws {
        let (code, isStored): (String, Bool) = step
        try await open { tab, other in
            other.setReply(.answer(status: 200, headers: ["Set-Cookie": "made\(id)=1; Path=/\(attribute)", "Content-Type": "text/html"], body: "<p>x</p>"))
            _ = await sent(by: code, in: tab, to: other)
            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            try await Task.sleep(nanoseconds: 50_000_000)
            #expect(await CookieJar.shared.header(for: WebURL("http://[::1]/"), method: "GET", by: .user)?.contains("made\(id)") == isStored)
        }
    }

    // MARK: - The cache

    @Test func aPageLoadedWithoutTheLoginIsNotShownToItsUser() async throws {
        try await open { tab, other in
            let address: String = try #require(tab.rootFrame.js.evaluate("other"))
            let path: String = "/cached/\(id)"
            other.setReply(.answer(status: 200, headers: ["Content-Type": "text/html", "Cache-Control": "max-age=600"], body: "<p>other</p>"))
            #expect(await sent(by: Self.embeds[2], in: tab, to: other, path: path) == "")
            #expect(await ScriptedSite.wait({ !tab.isLoading }))

            for _ in 0..<2 {
                tab.load(WebURL(address + path))
                #expect(await ScriptedSite.wait({ tab.url.path == path && !tab.isLoading }))
                tab.load(WebURL("about:blank"))
                #expect(await ScriptedSite.wait({ tab.url.scheme == "about" && !tab.isLoading }))
            }
            #expect(cookies(of: other, at: path).map({ kinds(in: $0) }) == ["", "strict lax new old"])
        }
    }

    // MARK: - Helpers

    private let server: LocalPageServer

    init() throws {
        server = try LocalPageServer(reply: .page("<body></body>"))
    }

    private func open(policy: String = "", _ check: (BrowserTab, LocalPageServer) async throws -> Void) async throws {
        let other: LocalPageServer = try LocalPageServer(reply: .page("<p>other</p>"))
        defer {
            other.stop()
            server.stop()
        }
        let port: Int = WebURL(try await other.start()).port
        await store(on: WebURL("http://[::1]:\(port)/"))
        server.setReply(.answer(status: 200, headers: ["Content-Type": "text/html", "Referrer-Policy": policy], body: "<html><head></head><body></body></html>"))
        try await ServedPage.open(server) { tab in
            tab.rootFrame.js.run(script: "test", code: "var other = 'http://[::1]:\(port)';")
            try await check(tab, other)
        }
    }

    private func store(on address: WebURL) async {
        for (name, attribute, age) in Self.kinds {
            await CookieJar.shared.receive("\(name)\(id)=1; Path=/\(attribute)", from: address, by: .user, now: Date() - age)
        }
    }

    private func sent(by code: String, in tab: BrowserTab, to target: LocalPageServer, path: String? = nil) async -> String {
        let path: String = path ?? "/s/\(id)"
        let base: String = target === server ? "location.origin" : "other"
        tab.rootFrame.js.run(script: "test", code: "var address = \(base) + '\(path)'; \(code)")
        _ = await ScriptedSite.wait({
            tab.browser?.advanceFrame()
            return !cookies(of: target, at: path).isEmpty
        })
        return kinds(in: cookies(of: target, at: path).last)
    }

    private func cookies(of target: LocalPageServer, at path: String) -> [String] {
        return zip(target.heads, target.cookies).filter({ $0.0.contains(" \(path) ") }).map({ $0.1 ?? "" })
    }

    private func kinds(in header: String?) -> String {
        let names: Set<Substring> = Set((header ?? "").split(separator: "; ").compactMap({ $0.split(separator: "=").first }))
        return Self.kinds.map(\.name).filter({ names.contains("\($0)\(id)") }).joined(separator: " ")
    }
}
