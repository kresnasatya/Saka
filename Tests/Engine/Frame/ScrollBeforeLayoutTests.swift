import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScrollBeforeLayoutTests {
    private static let rows: String = (0..<200).map({ "<p>row \($0)</p>" }).joined()
    private static let rules: String = "body, div, p { display: block; }"

    // MARK: - An image arrives, and its layout has not run yet

    @Test func scrollingPaintsWithTheLastFinishedLayout() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div>\(Self.rows)<p><img src=a></p><p>marker</p>\(Self.rows)</div>", rules: Self.rules)
        page.frame.paint()
        let image: ElementRef = try #require(page.firstElement(tag: "img"))
        page.frame.setScroll(page.tree.y(try #require(page.firstEmbedID(in: image))))
        image.dom.setPageImage(PageImage(image: makeTestImage(width: 64, height: 300), isReadable: true), of: image.id)
        LayoutInvalidation.imageChanged(image.ref)
        page.frame.setNeedsLayout()

        #expect(page.frame.repaintForScroll())
        #expect(Self.paints("marker", in: page.frame))

        page.frame.render()
        page.frame.paint()
        #expect(page.tree.height(try #require(page.firstEmbedID(in: image))) == 300)
        #expect(Self.paints("marker", in: page.frame))
        expectIncrementalMatchesFull(page)
    }

    @Test func aRemovedPartCanStillBeScrolledOver() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div>\(Self.rows)<p id=gone>gone</p><p>marker</p>\(Self.rows)</div>", rules: Self.rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.paint()
        let gone: ElementRef = try #require(page.firstElement(id: "gone"))
        page.frame.setScroll(page.tree.y(try #require(page.firstBlockID(in: gone))))
        page.frame.js.run(script: "test", code: "var p = document.getElementById('gone'), n = document.createElement('p'); n.textContent = 'fresh'; p.before(n); p.remove();")

        #expect(page.frame.repaintForScroll())
        page.frame.render()
        page.frame.paint()
        #expect(Self.paints("fresh", in: page.frame))
        #expect(!Self.paints("gone", in: page.frame))
        expectIncrementalMatchesFull(page)
    }

    @Test func otherLazyImagesAreLookedForMeanwhile() async throws {
        let html: String = """
            <html><head><style>\(Self.rules)</style></head><body><p><img id=a src="http://127.0.0.1:1/a.png"><img id=b loading=lazy src="http://127.0.0.1:1/b.png"></p></body></html>
            """
        try await ScriptedSite(files: ["/": html]).open { tab in
            tab.rootFrame.render()
            let images: [ElementRef] = treeToList(tab.rootFrame.nodes).compactMap({ $0.element }).filter({ $0.tag == "img" })
            for image: ElementRef in images { LayoutInvalidation.imageChanged(image.ref) }
            tab.rootFrame.runAnimationFrame()
            #expect(tab.isLoading)
        }
    }

    private static func paints(_ word: String, in frame: Frame) -> Bool {
        return frame.displayList.contains(where: { (op: DisplayOp) -> Bool in
            guard case .text(let text, _, _, _) = op else { return false }
            return text.contains(word)
        })
    }
}
