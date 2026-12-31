import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.12.5: a canvas keeps its context, also in another document.
@Suite(.serialized)
@MainActor
struct CanvasAdoptionTests {
    private static let setUp: String = """
        var d = w.document, box = document.getElementById('box'), c = document.createElement('canvas'), x = c.getContext('2d');
        c.width = c.height = 10; box.appendChild(c); x.fillStyle = 'red'; x.fillRect(0, 0, 10, 10);
        function pixel(context) { return Array.from(context.getImageData(5, 5, 1, 1).data).join(); }
        function fill(color) { x.fillStyle = color; x.fillRect(0, 0, 10, 10); }
        """

    // MARK: - The script object

    @Test(arguments: [
        ("d.body.appendChild(c); [c.getContext('2d') === x, x.canvas === c, pixel(x)].join('|')", "true|true|255,0,0,255"),
        ("d.body.appendChild(c); box.appendChild(c); [c.getContext('2d') === x, x.fillStyle, pixel(x)].join('|')", "true|red|255,0,0,255"),
        ("d.body.appendChild(c); box.appendChild(c); d.body.appendChild(c); fill('blue'); pixel(c.getContext('2d'))", "0,0,255,255"),
        ("var g = x.createLinearGradient(0, 0, 10, 0); d.body.appendChild(c); g.addColorStop(0, 'blue'); g.addColorStop(1, 'blue'); fill(g); pixel(x)", "0,0,255,255"),
        ("x.save(); x.translate(20, 0); d.body.appendChild(c); x.restore(); fill('blue'); pixel(x)", "0,0,255,255"),
        ("d.body.appendChild(c); w.CanvasRenderingContext2D.prototype.clearRect.call(x, 0, 0, 10, 10); pixel(x)", "0,0,0,0"),
        ("d.body.appendChild(c); c.width = 10; [pixel(x), x.fillStyle].join('|')", "0,0,0,0|black"),
        ("var late = document.createElement('canvas'); d.body.appendChild(late); var y = late.getContext('2d'); [y.canvas === late, y instanceof w.CanvasRenderingContext2D]", "true,true"),
        ("var copy = d.importNode(c); d.body.appendChild(copy); [copy.getContext('2d') === x, pixel(copy.getContext('2d')), pixel(x)].join('|')", "false|0,0,0,0|255,0,0,255"),
    ])
    func theContextMovesWithItsCanvas(code: String, expected: String) async throws {
        try await open { page in #expect(value(page, code) == expected) }
    }

    // MARK: - The new page

    @Test func theNewPageShowsWhatIsDrawnLater() async throws {
        try await open { page in
            page.outer.run(script: "move", code: "d.body.appendChild(c);")
            page.child.render()
            page.child.paint()
            try #require(!page.child.needsPaint)

            page.outer.run(script: "draw", code: "fill('blue');")

            #expect(page.child.needsPaint, "the drawing did not ask the new page to paint")
        }
    }

    @Test func drawingGoesOnAfterTheOldNodeIsFreed() async throws {
        try await open { page in
            let root: Frame = page.tab.rootFrame
            let old: NodeID = try #require(root.dom.descendants(of: root.dom.root, tag: "canvas").first)
            page.outer.run(script: "move", code: "d.body.appendChild(c);")
            root.render()
            page.outer.sweepNodes()
            try #require(!root.dom.contains(old))

            #expect(value(page, "fill('blue'); [x.fillStyle, pixel(x)].join('|')") == "blue|0,0,255,255")
        }
    }

    @Test func oneDocumentOwnsTheBitmap() async throws {
        try await open { page in
            let root: Frame = page.tab.rootFrame
            #expect(root.dom.side.embeds.canvases.contexts.count == 1)

            page.outer.run(script: "move", code: "d.body.appendChild(c);")

            #expect(root.dom.side.embeds.canvases.contexts.isEmpty)
            #expect(page.child.dom.side.embeds.canvases.contexts.count == 1)
        }
    }

    @Test func imagesComeFromTheNewPage() async throws {
        try await open { page in
            page.outer.run(script: "move", code: "d.body.appendChild(c); var i = d.createElement('img'); d.body.appendChild(i); fill('blue');")
            let image: any BrowserImage = try #require(PlatformServices.backend.makeImage(pixels: Array(repeating: 0xFF00_FF00, count: 100), width: 10, height: 10))
            let id: NodeID = try #require(page.child.dom.descendants(of: page.child.dom.root, tag: "img").first)
            page.child.dom.ref(id).element?.pageImage = PageImage(image: image, isReadable: true)

            #expect(value(page, "x.drawImage(i, 0, 0); pixel(x)") == "0,255,0,255")
        }
    }

    // MARK: - Helpers

    private func open(_ check: (IframePage) async throws -> Void) async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "setUp", code: Self.setUp)
            try await check(page)
        }
    }

    private func value(_ page: IframePage, _ code: String) -> String? {
        page.outer.engine.setGlobal("__code", .string(code))
        return page.outer.evaluate("(function () { try { return String((0, eval)(__code)); } catch (error) { return error.name + ': ' + error.message; } })()")
    }
}
