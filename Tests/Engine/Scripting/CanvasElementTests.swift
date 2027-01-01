import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

// HTML §4.12.5
@Suite(.serialized)
@MainActor
struct CanvasElementTests {
    @Test(arguments: [
        ("[c.width, c.height, document.createElement('canvas').width, document.createElement('canvas').height].join()", "40,40,300,150"), ("c.setAttribute('width', ' 12.5px'); c.width", "12"), ("c.setAttribute('width', 'x'); c.width", "300"), ("c.setAttribute('width', '-5'); c.width", "300"),
        ("c.width = '7'; [c.width, c.getAttribute('width')].join()", "7,7"), ("c.width = -1; c.width", "300"), ("c.getContext('2d') === x && x.canvas === c", "true"), ("c.getContext('webgl')", "null"), ("caught(function () { new CanvasRenderingContext2D(); })", "TypeError"),
    ])
    func theElementKnowsItsSize(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test(arguments: [
        ("x.fillRect(0, 0, 40, 40); c.width = 40; isClear(5, 5)", "true"), ("x.translate(9, 0); x.lineWidth = 7; c.height = 40; [x.getTransform().e, x.lineWidth, x.fillStyle].join()", "0,1,black"), ("x.fillRect(0, 0, 40, 40); c.setAttribute('height', '20'); [isClear(5, 5), c.height].join()", "true,20"),
        ("c.width = 80; x.fillRect(60, 0, 10, 10); x.fillStyle = 'red'; x.fillRect(60, 0, 10, 10); isRed(65, 5)", "true"), ("x.save(); c.width = 40; x.translate(5, 0); x.restore(); x.getTransform().e", "5"),
    ])
    func aNewSizeStartsOver(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    // HTML §4.12.5.1: the settings that the canvas works with, also when the page asked for others.
    @Test(arguments: [
        ("JSON.stringify(x.getContextAttributes())", #"{"alpha":true,"colorSpace":"srgb","colorType":"unorm8","desynchronized":false,"toneMapping":{"mode":"standard"},"willReadFrequently":false}"#),
        ("var y = document.getElementById('plain').getContext('2d', { alpha: false, colorSpace: 'display-p3', willReadFrequently: true }), a = y.getContextAttributes(); [a.alpha, a.colorSpace, a.willReadFrequently].join()", "true,srgb,false"),
        ("x.getContextAttributes() === x.getContextAttributes()", "false"), ("caught(function () { CanvasRenderingContext2D.prototype.getContextAttributes(); })", "TypeError"),
    ])
    func theContextTellsItsSettings(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test func theCSSSizeStretchesTheBitmapAndDoesNotChangeIt() {
        let page: LayoutTestPage = LayoutTestPage(html: "<div><canvas id=c width=400 height=200></canvas></div>", rules: "html, body, div { display: block; } #c { width: 200px; height: 100px; }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "draw", code: "var c = document.getElementById('c'), x = c.getContext('2d'); x.scale(2, 2); x.fillRect(0, 0, 200, 100); var r = c.getBoundingClientRect();")
        #expect(page.frame.js.evaluate("[r.width, r.height, c.width, c.height, x.getImageData(399, 199, 1, 1).data[3]].join()") == "200,100,400,200,255")

        page.frame.setNeedsPaint()
        page.frame.paint()
        let shown: [Rect] = page.frame.displayList.compactMap({ (op: DisplayOp) -> Rect? in
            if case .image(let image, _, let rect, _) = op, image.width == 400 { return rect }
            return nil
        })
        #expect(shown.map({ Size(width: $0.right - $0.left, height: $0.bottom - $0.top) }) == [Size(width: 200, height: 100)])
    }

    // MARK: - toDataURL

    // HTML §4.12.5.5
    @Test(arguments: [
        ("c.toDataURL().slice(0, 33)", "data:image/png;base64,iVBORw0KGgo"), ("c.toDataURL('image/JPEG').slice(0, 27)", "data:image/jpeg;base64,/9j/"), ("c.toDataURL('image/nope').slice(0, 15)", "data:image/png;"), ("c.toDataURL('image/jpeg; a=b').slice(0, 15)", "data:image/png;"),
        ("c.width = 0; c.toDataURL()", "data:,"), ("document.getElementById('plain').toDataURL().slice(0, 15)", "data:image/png;"), ("x.fillRect(0, 0, 9, 9); var a = c.toDataURL(); x.fillRect(9, 9, 9, 9); a !== c.toDataURL()", "true"),
        ("for (var i = 0; i < 400; i++) { x.fillStyle = 'rgb(' + i * 7 % 255 + ',' + i * 13 % 255 + ',9)'; x.fillRect(i % 20 * 2, Math.floor(i / 20) * 2, 2, 2); } c.toDataURL('image/jpeg', 0.1).length < c.toDataURL('image/jpeg', 1).length", "true"),
    ])
    func theCanvasBecomesAnAddress(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test(arguments: [("", 4, true), ("'image/jpeg', 1", 4, true)])
    func theImageHasTheSizeAndPixelsOfTheCanvas(arguments: String, x: Int, isRed: Bool) throws {
        let address: String = try #require(CanvasPage.value("x.fillRect(0, 0, 20, 40); c.toDataURL(\(arguments))"))
        let data: Data = try #require(Data(base64Encoded: String(address.drop(while: { $0 != "," }).dropFirst())))
        let image: any BrowserImage = try #require(PlatformServices.backend.imageDecoder.decode(data))
        #expect(image.width == 40 && image.height == 40)
        let pixels: PagePixels = PagePixels([.image(image: image, rendering: .auto, rect: Rect(left: 0, top: 0, right: 40, bottom: 40), version: 0)], width: 40, height: 40)
        let color: BrowserColor = pixels.color(x: 5, y: 20)
        #expect(color.red > 0.97 && color.green < 0.03 && color.blue < 0.03)
        let other: BrowserColor = pixels.color(x: 35, y: 20)
        #expect(other.red < 0.03 && other.green < 0.03 && other.alpha == (arguments.isEmpty ? 0 : 1))
    }
}
