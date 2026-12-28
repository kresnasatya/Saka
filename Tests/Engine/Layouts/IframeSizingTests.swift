import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct IframeSizingTests {
    @Test(arguments: [
        ("", "", 300, 150), ("", "width: 200px; height: 65px", 200, 65), ("width=100 height=80", "", 100, 80), ("width=100 height=80", "height: 65px", 100, 65), ("width=100 height=80", "width: 50px", 50, 80),
        ("", "width: 50%; height: 0", 300, 0), ("", "width: 100px; aspect-ratio: 2 / 1", 100, 50), ("", "height: 40px; aspect-ratio: 2 / 1", 80, 40), ("", "max-width: 120px", 120, 150),
        ("", "width: 100px; height: 60px; padding: 5px; box-sizing: border-box", 90, 50), ("", "width: 100px; height: 60px; padding: 5px", 100, 60),
    ] as [(String, String, CGFloat, CGFloat)])
    func cssComesBeforeTheAttributes(attributes: String, css: String, width: CGFloat, height: CGFloat) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div><iframe \(attributes) style='\(css)'></iframe></div>", rules: "html { width: 600px; } body, div { display: block; width: 600px; }")
        let iframe: ElementRef = try #require(page.firstElement(tag: "iframe"))
        let id: LayoutID = try #require(page.firstEmbedID(in: iframe))
        #expect(page.tree.width(id) == width)
        #expect(page.tree.height(id) == height)
        expectIncrementalMatchesFull(page)
    }

    @Test func aNewSizeIsFollowed() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div><iframe></iframe></div>", rules: "body, div { display: block; }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: "var f = document.querySelector('iframe'); f.style.width = '310px'; f.style.height = '65px'; var r = f.getBoundingClientRect(); f.style.height = '0px';")
        #expect(page.frame.js.evaluate("r.width + 'x' + r.height") == "310x65")
        page.frame.render()
        expectIncrementalMatchesFull(page)
    }
}
