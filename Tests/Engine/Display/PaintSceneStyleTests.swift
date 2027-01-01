import Testing

@testable import Engine
@testable import TestSupport

@Suite @MainActor struct PaintSceneStyleTests {
    @Test func boxesThatLookTheSameShareOneStyle() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<p id=a>one</p><p id=b>two</p><p id=c class=red>three</p>",
            rules: "body, p { display: block; } .red { background-color: red; }"
        )
        let nodes: [PaintNode] = try Self.scene(of: page)
        let surfaces: [PaintSurface] = try ["a", "b", "c"].map({ (id: String) -> PaintSurface in
            let element: ElementRef = try #require(page.firstElement(id: id))
            return try #require(nodes.first(where: { $0.links.dom == element.ref.id })).surface
        })

        #expect(surfaces[0].shared === surfaces[1].shared)
        #expect(surfaces[0].shared !== surfaces[2].shared)
        #expect(surfaces[2].style.visual.background.color == BrowserColor(cssName: "red"))
    }

    @Test func anAnonymousBoxDoesNotTakeTheLookOfItsElement() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<div><span id=a>text</span><p>block</p></div>",
            rules: "body, div, p { display: block; } #a { background-color: red; }"
        )
        let element: ElementRef = try #require(page.firstElement(id: "a"))
        let tree: LayoutTree = page.tree
        let anonymous: PaintNode = try #require(Self.scene(of: page).first(where: { $0.links.dom == element.ref.id && tree.isAnonymousBox($0.links.id) }))

        #expect(anonymous.surface.style.visual.background.color == nil)
        #expect(element.style.computed.visual.background.color == BrowserColor(cssName: "red"))
    }

    // MARK: - Helpers

    private static func scene(of page: LayoutTestPage) throws -> [PaintNode] {
        var builder: PaintSceneBuilder = try #require(PaintSceneBuilder(page.frame.paintPages()))
        let frame: Int? = builder.build(page.frame.links.id)
        let index: Int = try #require(frame)
        return builder.sink.scenes[index].nodes
    }
}
