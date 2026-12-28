import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CanvasBridgeTests {
    @Test func canvasAcceptsNumbersWrittenAsText() throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<canvas id="c" width="20" height="20"></canvas>"#, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "draw", code: """
            var context = document.getElementById('c').getContext('2d');
            context.fillStyle = 'red';
            context.fillRect('0', '0', '10', 10);
            context.fillRect(undefined, 0, 5, 5);
            """)

        let element: ElementRef = try #require(page.firstElement(id: "c"))
        let image: any BrowserImage = try #require(element.canvasContext?.image())
        let area: Rect = Rect(left: 0, top: 0, right: 20, bottom: 20)
        let pixels: PagePixels = PagePixels(
            [.image(image: image, rendering: .auto, rect: area, version: 0)], width: 20, height: 20
        )
        #expect(pixels.matches(BrowserColor(red: 1, green: 0, blue: 0), x: 5, y: 5))
        #expect(pixels.isClear(x: 15, y: 15))
    }
}
