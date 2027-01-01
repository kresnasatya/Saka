import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PageSourceTests {
    @Test func pageSourceInstalledOnTheMainActorDoesNotFreezeAPageThatChangesItsDOM() async throws {
        let host: String = "page-source-\(UUID().uuidString.lowercased()).example"
        let pagePath: String = "/\(UUID().uuidString)"
        let stylePath: String = "/\(UUID().uuidString).css"
        let page: String = """
            <html><head><link rel="stylesheet" href="\(stylePath)"></head>
            <body><div id="bars"></div>
            <script>document.getElementById('bars').innerHTML = '<p>up</p>';</script>
            </body></html>
            """

        let loaded: Bool = try await PageSourceOverride.with({ (scheme: String, requested: String) in
            switch requested {
            case pagePath: return (200, [:], page)
            case stylePath: return (200, ["content-type": "text/css"], "p { color: red; }")
            default: return nil
            }
        }) {
            let browser: Browser = PageSourceOverride.browser()
            browser.usesAsyncLayout = false
            browser.resize(to: Size(width: 800, height: 600))
            browser.newTab(WebURL("https://\(host)\(pagePath)"))
            browser.pauseAnimationTimer()
            let tab: BrowserTab = try #require(browser.activeTab)
            return await Self.pump({ tab.isLoaded })
        }

        #expect(loaded)
    }

    @Test func aFakeSiteAnswersOnlyForItself() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page("server"))
        defer { server.stop() }
        let port: Int = WebURL(try await server.start()).port
        let path: String = NSTemporaryDirectory() + "page-source-\(UUID().uuidString).html"
        try "file".write(toFile: path, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: path) }

        let answers: [String] = try await PageSourceOverride.with({ (_: String, requested: String) in requested == path ? (200, [:], "fake") : nil }) {
            var answers: [String] = []
            for site: String in ["https://fake.example", "http://127.0.0.1:\(port)", "http://[::1]:\(port)", "file://"] {
                var content: RequestContent = RequestContent.get(by: .user)
                content.modes.pageSource = PageSourceOverride.pageSource
                answers.append(try await WebURL(site + path).request(content: content, bypassingCache: true).content)
            }
            return answers
        }

        #expect(answers == ["fake", "server", "server", "file"])
    }

    private static func pump(_ condition: () -> Bool) async -> Bool {
        let deadline: Date = Date().addingTimeInterval(10)
        while !condition() {
            guard Date() < deadline else { return false }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        return true
    }
}
