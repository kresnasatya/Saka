import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.12.5.1.16
@Suite(.serialized)
@MainActor
struct CanvasPixelTests {
    // MARK: - ImageData

    @Test(arguments: [
        ("var d = new ImageData(2, 3); [d.width, d.height, d.data.length, d.data instanceof Uint8ClampedArray, d.colorSpace, d.data[5]].join()", "2,3,24,true,srgb,0"), ("var a = new Uint8ClampedArray(16), d = new ImageData(a, 2); [d.height, d.data === a, Object.prototype.toString.call(d)].join()", "2,true,[object ImageData]"),
        ("var d = x.createImageData(-3, 2); [d.width, d.height, d.data.join('') === '0'.repeat(24)].join()", "3,2,true"), ("var d = x.getImageData(0, 0, 4, 5), e = x.createImageData(d); [e.width, e.height, e !== d].join()", "4,5,true"),
        ("[function () { new ImageData(0, 1); }, function () { new ImageData(1); }, function () { new ImageData(new Uint8ClampedArray(5), 1); }, function () { new ImageData(new Uint8ClampedArray(12), 2); }, function () { new ImageData(new Uint8ClampedArray(16), 2, 3); }, function () { new ImageData([0, 0, 0, 0], 1); }].map(caught).join()", "IndexSizeError,TypeError,InvalidStateError,IndexSizeError,IndexSizeError,IndexSizeError"),
        ("[function () { x.createImageData(0, 1); }, function () { x.createImageData(NaN, 1); }, function () { x.getImageData(0, 0, 1, 0); }, function () { x.getImageData(0, 0, Infinity, 1); }, function () { x.getImageData(0, 0, 1); }, function () { x.putImageData({}, 0, 0); }].map(caught).join()", "IndexSizeError,TypeError,IndexSizeError,TypeError,TypeError,TypeError"),
    ])
    func imageDataIsMade(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    // MARK: - Reading

    @Test(arguments: [
        ("x.fillRect(10, 10, 5, 5); [pixel(10, 10), pixel(14, 14), pixel(15, 14), pixel(9, 10)].join('|')", "255,0,0,255|255,0,0,255|0,0,0,0|0,0,0,0"), ("x.fillStyle = 'rgba(0, 128, 255, 0.5)'; x.fillRect(0, 0, 40, 40); var p = x.getImageData(3, 3, 1, 1).data; [Math.abs(p[1] - 128) < 3, p[2], Math.abs(p[3] - 128) < 2].join()", "true,255,true"),
        ("x.fillRect(0, 0, 40, 40); [pixel(-1, 0), pixel(40, 0), pixel(0, 40), pixel(39, 39)].join('|')", "0,0,0,0|0,0,0,0|0,0,0,0|255,0,0,255"), ("x.fillRect(5, 6, 1, 1); var d = x.getImageData(6, 8, -3, -4); [d.width, d.height, d.data.indexOf(255) / 4].join()", "3,4,8"),
        ("x.fillRect(1, 0, 1, 1); x.getImageData(0, 0, 3, 1).data.join()", "0,0,0,0,255,0,0,255,0,0,0,0"), ("x.translate(20, 20); x.rotate(1); x.fillRect(-50, -50, 100, 100); pixel(1.9, '2')", "255,0,0,255"), ("x.fillRect(0, 0, 40, 40); pixel(0, 0); x.clearRect(0, 0, 40, 40); x.fillRect(1, 1, 1, 1); [isClear(0, 0), isRed(1, 1)].join()", "true,true"),
    ])
    func pixelsAreRead(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    // The canvas is drawn finer on a sharp screen, and still has one pixel for each unit.
    @Test func aSharpScreenDoesNotChangeThePixels() throws {
        let context: CanvasRenderingContext2D = try #require(CanvasRenderingContext2D(width: 10, height: 10, scale: 2))
        context.setStyle("fillStyle", "red")
        context.fillRect(Rect(left: 3, top: 4, right: 4, bottom: 5))
        #expect(context.pixels(PixelArea(left: 2, top: 4, width: 3, height: 1)) == [0, 0xFF00_00FF, 0])
        context.fillRect(Rect(left: 2, top: 4, right: 3, bottom: 5))
        #expect(context.pixels(PixelArea(left: 2, top: 4, width: 3, height: 1)) == [0xFF00_00FF, 0xFF00_00FF, 0])
    }

    // MARK: - Writing

    @Test(arguments: [
        ("var d = x.createImageData(2, 1); d.data.set([1, 2, 3, 255, 250, 251, 252, 255]); x.putImageData(d, 5, 6); [pixel(5, 6), pixel(6, 6), pixel(7, 6)].join('|')", "1,2,3,255|250,251,252,255|0,0,0,0"), ("x.fillRect(0, 0, 40, 40); x.putImageData(x.createImageData(5, 5), 10, 10); [isClear(12, 12), isRed(16, 12)].join()", "true,true"),
        ("var d = x.createImageData(4, 4); d.data.fill(255); x.putImageData(d, 0, 0, 1, 1, 2, 2); [isClear(0, 0), pixel(1, 1), pixel(2, 2), isClear(3, 3)].join('|')", "true|255,255,255,255|255,255,255,255|true"), ("var d = x.createImageData(4, 4); d.data.fill(255); x.putImageData(d, 0, 0, 3, 3, -2, -2); [isClear(0, 0), isClear(1, 1), pixel(0, 0) === pixel(1, 1), isClear(3, 3)].join()", "true,false,false,true"),
        ("var d = x.createImageData(4, 4); d.data.fill(255); x.translate(20, 20); x.scale(3, 3); x.putImageData(d, 0, 0); [pixel(3, 3), isClear(4, 4), isClear(21, 21)].join('|')", "255,255,255,255|true|true"), ("var d = x.createImageData(3, 3); d.data.fill(255); x.putImageData(d, -2, 38); [pixel(0, 39), isClear(1, 39)].join('|')", "255,255,255,255|true"),
        ("x.fillRect(3, 3, 9, 9); var d = x.getImageData(0, 0, 40, 40); x.clearRect(0, 0, 40, 40); x.putImageData(d, 0, 0); var e = x.getImageData(0, 0, 40, 40); d.data.every(function (v, i) { return v === e.data[i]; })", "true"),
    ])
    func pixelsAreWritten(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test func aBigCanvasIsReadInTime() {
        #expect(CanvasPage.value("c.width = c.height = 1000; x.fillStyle = 'red'; x.fillRect(999, 999, 1, 1); var began = Date.now(), d = x.getImageData(0, 0, 1000, 1000); x.putImageData(d, 0, 0); [d.data[3999996], isRed(999, 999), Date.now() - began < 4000].join()") == "255,true,true")
    }

    // MARK: - Images of other sites

    // HTML §4.12.5.6
    @Test(arguments: [
        ("caught(function () { x.getImageData(0, 0, 1, 1); })", true, "none"), ("caught(function () { x.getImageData(0, 0, 1, 1); })", false, "SecurityError"), ("caught(function () { c.toDataURL(); })", true, "none"), ("caught(function () { c.toDataURL(); })", false, "SecurityError"),
        ("x.clearRect(0, 0, 40, 40); caught(function () { c.toDataURL(); })", false, "SecurityError"), ("c.width = 40; caught(function () { c.toDataURL(); })", false, "none"), ("x.putImageData(new ImageData(40, 40), 0, 0); caught(function () { x.getImageData(0, 0, 1, 1); })", false, "SecurityError"),
        ("document.getElementById('i').src = 'https://a.example/own.png'; caught(function () { c.toDataURL(); })", false, "SecurityError"),
    ])
    func anImageOfAnotherSiteCannotBeRead(code: String, isReadable: Bool, expected: String) {
        let value: String? = CanvasPage.value("x.drawImage(document.getElementById('i'), 0, 0); \(code)", prepare: { (page: LayoutTestPage) -> Void in
            page.firstElement(id: "i")?.pageImage = PageImage(image: makeTestImage(), isReadable: isReadable)
        })
        #expect(value == expected)
    }

    @Test(arguments: [
        (["https://a.example/x.png"], true), (["data:image/png;base64,AA"], true), (["https://b.example/x.png"], false), (["http://a.example/x.png"], false), (["https://a.example/x.png", "https://b.example/y.png"], false),
        (["https://a.example/x.png", "https://b.example/y.png", "https://a.example/z.png"], false), (["file:///tmp/x.png"], false), ([], false),
    ])
    func everyAddressOnTheWayCounts(addresses: [String], expected: Bool) {
        let page: LayoutTestPage = LayoutTestPage(html: "", rules: "")
        page.frame.setURL(WebURL("https://a.example/"))
        #expect(page.frame.canRead(imageFrom: addresses.map({ WebURL($0) })) == expected)
    }
}
