import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DataImageTests {
    nonisolated private static let png: String = "image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC"

    // Fetch §4.3 "scheme fetch"
    @Test(arguments: ["src=\"data:\(png)\"", "src=\" DATA:\(png)\"", "loading=lazy src=\"data:\(png)\"", "src=\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='4' height='4'/%3E\"", "src=\"data:image/svg+xml;charset=utf-8;BASE64,PHN2ZyB4bWxucz0naHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmcnIHdpZHRoPSc0JyBoZWlnaHQ9JzQnLz4%3D\""])
    func anImageInItsOwnAddressIsShown(attributes: String) async throws {
        try await ScriptedSite(files: ["/": "<html><body><img id=i \(attributes)></body></html>"]).open({ (tab: BrowserTab) -> Void in
            #expect(await ScriptedSite.wait({
                tab.browser?.advanceFrame()
                return Self.image(tab, "i")?.isReadable == true
            }))
        })
    }

    @Test func aBackgroundIsShown() async throws {
        try await ScriptedSite(files: ["/": "<html><body><p id=p style=\"background-image: url(data:\(Self.png))\">x</p></body></html>"]).open({ (tab: BrowserTab) -> Void in
            #expect(await ScriptedSite.wait({
                tab.browser?.advanceFrame()
                return tab.rootFrame.dom.side.images.backgrounds.count == 1
            }))
        })
    }

    @Test func thePolicyOfThePageStillDecides() async throws {
        let site: ScriptedSite = ScriptedSite(files: ["/": "<html><body><img id=i src=\"data:\(Self.png)\"></body></html>"], pageHeaders: ["content-security-policy": "img-src 'self'"])
        try await site.open({ (tab: BrowserTab) -> Void in
            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(Self.image(tab, "i") == nil)
        })
    }

    @Test func aLoadedImageCanBeDrawnAndRead() async throws {
        try await ScriptedSite(files: ["/": "<html><body><img id=i src=\"data:\(Self.png)\"><canvas id=c></canvas></body></html>"]).open({ (tab: BrowserTab) -> Void in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("var x = document.getElementById('c').getContext('2d'); x.drawImage(document.getElementById('i'), 0, 0, 9, 9); String(x.getImageData(4, 4, 1, 1).data[3])") == "255" }))
        })
    }

    // HTML §4.12.5.6
    @Test func aRedirectToAnotherOriginIsNoticed() async throws {
        let target: LocalPageServer = try LocalPageServer(reply: .bytes(Data([1]), type: "image/png"))
        let source: LocalPageServer = try LocalPageServer(reply: .page(""))
        defer {
            target.stop()
            source.stop()
        }
        let targetAddress: String = try await target.start()
        let sourceAddress: String = try await source.start()
        let page: LayoutTestPage = LayoutTestPage(html: "", rules: "")
        page.frame.setURL(WebURL(sourceAddress))

        source.setReply(.bytes(Data([1]), type: "image/png"))
        #expect(page.frame.canRead(imageFrom: try await WebURL(sourceAddress).requestRawBytes().addresses))
        source.setReply(.redirect(targetAddress))
        #expect(!page.frame.canRead(imageFrom: try await WebURL(sourceAddress + "?2").requestRawBytes().addresses))
        #expect(!target.requests.isEmpty)
    }

    private static func image(_ tab: BrowserTab, _ id: String) -> PageImage? {
        return treeToList(tab.rootFrame.nodes).compactMap({ $0.element }).first(where: { $0.attributes["id"] == id })?.pageImage
    }
}
