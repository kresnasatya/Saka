import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.12.5.1.12
@Suite(.serialized)
@MainActor
struct CanvasStrokeTextTests {
    private static let count: String = "function count() { var d = x.getImageData(0, 0, 40, 40).data, n = 0; for (var i = 3; i < d.length; i += 4) if (d[i] > 100) n++; return n; }"

    @Test(arguments: [
        ("x.font = '40px Arial'; x.lineWidth = 1; x.strokeText('I', 10, 38); var line = count(); x.clearRect(0, 0, 40, 40); x.fillText('I', 10, 38); [line > 20, line < count()]", "true,true"),
        ("x.font = '40px Arial'; x.lineWidth = 1; x.strokeText('O', 2, 36); var thin = count(); x.lineWidth = 5; x.strokeText('O', 2, 36); count() > thin * 1.5", "true"),
        ("x.font = '40px Arial'; x.lineWidth = 3; x.strokeStyle = 'blue'; x.fillStyle = 'red'; x.strokeText('I', 10, 38); var d = x.getImageData(0, 0, 40, 40).data, red = 0, blue = 0; for (var i = 0; i < d.length; i += 4) { red += d[i]; blue += d[i + 2]; } [red, blue > 1000]", "0,true"),
        ("x.strokeText('', 10, 38); x.strokeText('a', NaN, 5); x.strokeText('a', 5, Infinity); count()", "0"),
        ("x.font = '20px Arial'; x.translate(0, 20); x.scale(1, 0.5); x.strokeText('H', 0, 0); var d = x.getImageData(0, 0, 40, 40).data, above = 40, below = 0; for (var i = 0; i < 1600; i++) if (d[i * 4 + 3] > 40) { above = Math.min(above, i / 40 | 0); below = Math.max(below, i / 40 | 0); } [above >= 11 && above <= 13, below >= 19 && below <= 20]", "true,true"),
        ("caught(function () { x.strokeText('a', 1); })", "TypeError"), ("caught(function () { CanvasRenderingContext2D.prototype.strokeText.call({}, 'a', 1, 1); })", "TypeError"), ("x.strokeText('a', 1, 1)", "undefined"), ("x.beginPath(); x.rect(0, 0, 9, 9); x.strokeText('a', 20, 20); x.fill(); isRed(4, 4)", "true"),
    ])
    func theOutlineOfTheTextIsDrawn(code: String, expected: String) {
        #expect(CanvasPage.value("\(Self.count) \(code)") == expected)
    }

    @Test func theOutlineLiesWhereTheFilledTextLies() {
        #expect(CanvasPage.value("""
            function box() { var d = x.getImageData(0, 0, 40, 40).data, b = [99, 99, 0, 0]; for (var i = 0; i < 1600; i++) if (d[i * 4 + 3] > 40) { b = [Math.min(b[0], i % 40), Math.min(b[1], i / 40 | 0), Math.max(b[2], i % 40), Math.max(b[3], i / 40 | 0)]; } return b; }
            x.font = '24px Arial'; x.lineWidth = 1; x.fillText('Ag', 4, 26); var filled = box(); x.clearRect(0, 0, 40, 40); x.strokeText('Ag', 4, 26); var line = box();
            line.every(function (edge, i) { return Math.abs(edge - filled[i]) <= 1; })
        """) == "true")
    }
}
