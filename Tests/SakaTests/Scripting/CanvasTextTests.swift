import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.12.5.1.5 and §4.12.5.1.12
@Suite(.serialized)
@MainActor
struct CanvasTextTests {
    @Test(arguments: [
        ("[x.font, document.createElement('canvas').getContext('2d').font].join()", "10px sans-serif,10px sans-serif"), ("x.font = 'bold 20px Arial'; x.font", "bold 20px Arial"), ("x.font = '  ITALIC   700  12.5PX/1.5  \\'My Font\\', serif '; x.font", "italic bold 12.5px \"My Font\", serif"),
        ("x.font = '400 12px a'; x.font", "12px a"), ("x.font = 'normal 300 1.5em x, y'; x.font", "300 24px x, y"), ("x.font = '12pt serif'; x.font", "16px serif"), ("x.font = 'small-caps 10px / 20px serif'; x.font", "small-caps 10px serif"),
        ("x.font = '20px serif'; ['', '30px', 'Arial', 'inherit', 'bold', '30 serif', '30px;serif', 'red 30px serif', '-5px serif'].forEach(function (f) { x.font = f; }); x.font", "20px serif"), ("x.font = '20px serif'; x.save(); x.font = '9px a'; x.restore(); x.font", "20px serif"),
    ])
    func theFontIsUnderstood(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test(arguments: [
        ("var m = x.measureText('Hello'); [m instanceof TextMetrics, m.width > 10, Object.prototype.toString.call(m)].join()", "true,true,[object TextMetrics]"), ("x.font = '20px monospace'; var a = x.measureText('iiii').width, b = x.measureText('MMMM').width; [near(a, b), near(a, 48)].join()", "true,false"),
        ("x.font = '10px serif'; var a = x.measureText('wide').width; x.font = '40px serif'; var b = x.measureText('wide').width; b > a * 3.8 && b < a * 4.2", "true"), ("x.font = '30px Arial'; var a = x.measureText('text').width; x.font = 'bold 30px Arial'; x.measureText('text').width > a", "true"),
        ("x.font = '30px serif'; var a = x.measureText('text').width; x.font = '30px monospace'; x.measureText('text').width !== a", "true"), ("x.measureText('').width", "0"), ("near(x.measureText('a\\nb').width, x.measureText('a b').width)", "true"), ("caught(function () { x.measureText(); })", "TypeError"),
        ("x.font = '40px Arial'; var m = x.measureText('x'), g = x.measureText('g'), T = x.measureText('T'); [g.actualBoundingBoxDescent > m.actualBoundingBoxDescent + 5, T.actualBoundingBoxAscent > m.actualBoundingBoxAscent + 5, T.fontBoundingBoxAscent >= T.actualBoundingBoxAscent, near(m.fontBoundingBoxAscent, T.fontBoundingBoxAscent), near(T.emHeightAscent + T.emHeightDescent, 40), T.alphabeticBaseline].join()", "true,true,true,true,true,0"),
        ("x.font = '40px Arial'; var m = x.measureText('  '); [m.width > 0, m.actualBoundingBoxAscent, m.actualBoundingBoxRight].join()", "true,0,0"), ("x.scale(3, 3); var a = x.measureText('abc').width; x.resetTransform(); near(a, x.measureText('abc').width)", "true"),
    ])
    func textIsMeasured(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test func theMeasuredBoxHoldsTheDrawnText() {
        #expect(CanvasPage.value("""
            x.font = '24px Arial'; var m = x.measureText('Ag'); x.fillText('Ag', 4, 26);
            var d = x.getImageData(0, 0, 40, 40).data, left = 99, right = 0, above = 99, below = 0;
            for (var i = 0; i < 1600; i++) if (d[i * 4 + 3] > 40) { left = Math.min(left, i % 40); right = Math.max(right, i % 40); above = Math.min(above, i / 40 | 0); below = Math.max(below, i / 40 | 0); }
            [Math.abs(left - (4 - m.actualBoundingBoxLeft)) <= 1.5, Math.abs(right + 1 - (4 + m.actualBoundingBoxRight)) <= 1.5, Math.abs(above - (26 - m.actualBoundingBoxAscent)) <= 1.5, Math.abs(below + 1 - (26 + m.actualBoundingBoxDescent)) <= 1.5].join()
        """) == "true,true,true,true")
    }
}
