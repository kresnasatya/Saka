import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NextPageTests {
    private static let image: String = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC"

    @Test func theFocusStaysBehind() async throws {
        let pages: [String: String] = ["/": "<p>old</p><input id=a>", "/following": "<p>new</p><input id=b>"]
        try await SlowSite.open(pages) { tab, site in
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('a').focus()")
            let focused: NodeID = try #require(tab.focus?.id)

            try await Self.goOn(tab, to: site.address("/following"))

            let field: NodeID = try #require(tab.rootFrame.dom.descendants(of: tab.rootFrame.dom.root, tag: "input").first)
            try #require(field == focused)
            #expect(tab.focus == nil)
            tab.type("x")
            tab.rootFrame.js.run(script: "test", code: "var log = [], b = document.getElementById('b'); b.addEventListener('focus', function () { log.push('focus'); });")
            #expect(tab.rootFrame.js.evaluate("b.value") == "")
            #expect(tab.rootFrame.js.evaluate("b.focus(); [log.join(), b.matches(':focus')].join()") == "focus,true")
            tab.type("y")
            #expect(tab.rootFrame.js.evaluate("b.value") == "y")
        }
    }

    @Test func aBackgroundThatFailedIsAskedForAgain() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .answer(status: 404, headers: [:], body: ""))
        defer { server.stop() }
        let pages: [String: String] = ["/": Self.page("old", background: try await server.start())]
        try await SlowSite.open(pages) { tab, _ in
            try #require(await Self.draw(tab, until: { server.requests.count == 1 && !tab.isLoading }))
            #expect(tab.rootFrame.dom.side.images.backgrounds.isEmpty)

            server.setReply(.bytes(Self.imageBytes, type: "image/png"))
            tab.reload()

            #expect(await Self.draw(tab, until: { tab.rootFrame.dom.side.images.backgrounds.count == 1 }))
            #expect(server.requests.count == 2)
        }
    }

    @Test func aBackgroundThatFailedIsAskedForOnlyOnce() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .answer(status: 404, headers: [:], body: ""))
        defer { server.stop() }
        let pages: [String: String] = ["/": Self.page("old", background: try await server.start())]
        try await SlowSite.open(pages) { tab, _ in
            try #require(await Self.draw(tab, until: { server.requests.count == 1 && !tab.isLoading }))

            for color: String in ["red", "green", "blue"] {
                tab.rootFrame.js.run(script: "test", code: "document.getElementsByTagName('p')[0].style.color = '\(color)'")
                tab.browser?.advanceFrame()
                #expect(!tab.isLoading)
            }

            #expect(server.requests.count == 1)
        }
    }

    @Test func aBackgroundOfTheOldPageDoesNotKeepTheTabLoading() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .held)
        defer { server.stop() }
        let address: String = try await server.start()
        try await SlowSite.open(["/": "<p id=p>old</p>", "/slow": "<p>new</p>"]) { tab, site in
            tab.load(site.address("/slow"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow") }))
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('p').style.backgroundImage = 'url(\(address))'")
            try #require(await Self.draw(tab, until: { tab.rootFrame.state.document.resources.images.backgroundFetches[address] != nil }))

            site.release()

            #expect(await ScriptedSite.wait({ tab.url.path == "/slow" && !tab.isLoading }))
            #expect(await Self.draw(tab, until: { Self.shownText(tab).contains("new") }))
        }
    }

    @Test func aBackgroundThatIsReadyTooLateIsNotKept() async throws {
        try await SlowSite.open(["/": Self.page("old", background: Self.image)]) { tab, _ in
            let frame: Frame = tab.rootFrame
            tab.browser?.advanceFrame()
            try #require(tab.isLoading)
            try #require(frame.state.document.resources.images.backgroundCache.isEmpty)

            frame.replaceDOM(HTMLParser(body: "<p>new</p>").parse())

            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(frame.state.document.resources.images.backgroundCache.isEmpty)
        }
    }

    @Test func itIsPaintedBeforeItsScriptsArrive() async throws {
        let pages: [String: String] = ["/": "<p>old</p>", "/following": #"<p>new</p><script src="/slow.js"></script>"#, "/slow.js": "window.ran = 1"]
        try await SlowSite.open(pages) { tab, site in
            tab.load(site.address("/following"))
            try #require(await ScriptedSite.wait({ site.wasAsked("/slow.js") }))

            #expect(await Self.draw(tab, until: { Self.shownText(tab).contains("new") }))

            #expect(tab.rootFrame.js.evaluate("typeof window.ran") == "undefined")
            site.release()
            #expect(await ScriptedSite.wait({ !tab.isLoading }))
        }
    }

    // MARK: - Helpers

    private static var imageBytes: Data { Data(base64Encoded: String(image.split(separator: ",")[1])) ?? Data() }

    private static func page(_ text: String, background: String) -> String {
        return "<p style=\"background-image: url(\(background))\">\(text)</p>"
    }

    private static func goOn(_ tab: BrowserTab, to address: WebURL) async throws {
        tab.load(address)
        try #require(await ScriptedSite.wait({ tab.url.path == address.path && !tab.isLoading }))
    }

    private static func draw(_ tab: BrowserTab, until condition: () -> Bool) async -> Bool {
        return await ScriptedSite.wait({
            tab.browser?.advanceFrame()
            return condition()
        })
    }

    private static func shownText(_ tab: BrowserTab) -> [String] {
        return tab.displayList.compactMap({ (op: DisplayOp) -> String? in
            guard case .text(let text, _, _, _) = op else { return nil }
            return text
        })
    }
}
