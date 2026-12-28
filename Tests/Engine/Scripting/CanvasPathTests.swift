import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.12.5.1.6
@Suite(.serialized)
@MainActor
struct CanvasPathTests {
    @Test(arguments: [
        ("x.arc(20, 20, 10, 0, Math.PI * 2); x.fill(); [isRed(20, 20), isRed(12, 20), isRed(20, 28), isClear(11, 11), isClear(31, 20)].join()", "true,true,true,true,true"),
        ("x.arc(20, 20, 10, 0, Math.PI); x.fill(); [isRed(20, 25), isClear(20, 15)].join()", "true,true"), ("x.arc(20, 20, 10, 0, Math.PI, true); x.fill(); [isClear(20, 25), isRed(20, 15)].join()", "true,true"),
        ("x.arc(20, 20, 10, 0, 99); x.fill(); [isRed(20, 25), isRed(20, 15)].join()", "true,true"), ("x.arc(20, 20, 10, Math.PI / 2, 0); x.lineTo(20, 20); x.fill(); [isClear(24, 24), isRed(15, 15), isRed(15, 25), isRed(24, 15)].join()", "true,true,true,true"),
        ("x.moveTo(2, 2); x.lineWidth = 4; x.arc(30, 2, 5, Math.PI, 0); x.stroke(); isRed(12, 2)", "true"), ("x.ellipse(20, 20, 18, 5, 0, 0, 7); x.fill(); [isRed(4, 20), isRed(20, 23), isClear(20, 28), isClear(4, 24)].join()", "true,true,true,true"),
        ("x.ellipse(20, 20, 18, 5, Math.PI / 2, 0, 7); x.fill(); [isRed(20, 4), isClear(4, 20)].join()", "true,true"), ("x.moveTo(0, 40); x.quadraticCurveTo(20, -40, 40, 40); x.fill(); [isRed(20, 5), isRed(20, 35), isClear(2, 10), isClear(37, 10)].join()", "true,true,true,true"),
        ("x.moveTo(0, 40); x.bezierCurveTo(0, 0, 40, 0, 40, 40); x.fill(); [isRed(20, 20), isClear(20, 5), isClear(1, 5)].join()", "true,true,true"), ("x.rect(10, 10, 5, 5); x.rect(20, 20, -5, 5); x.fill(); [isRed(12, 12), isRed(17, 22), isClear(22, 22)].join()", "true,true,true"),
        ("x.lineWidth = 4; x.moveTo(10, 10); x.lineTo(30, 10); x.lineTo(30, 30); x.closePath(); x.stroke(); isRed(20, 20)", "true"), ("x.lineWidth = 4; x.moveTo(10, 10); x.lineTo(30, 10); x.lineTo(30, 30); x.stroke(); isClear(20, 20)", "true"),
        ("x.lineWidth = 4; x.moveTo(10, 10); x.lineTo(30, 10); x.lineTo(30, 30); x.closePath(); x.lineTo(10, 30); x.stroke(); isRed(10, 25)", "true"), ("x.rect(0, 0, 40, 40); x.rect(10, 10, 20, 20); x.fill('evenodd'); [isRed(5, 5), isClear(20, 20)].join()", "true,true"),
        ("x.quadraticCurveTo(10, 10, 30, 10); x.lineWidth = 4; x.stroke(); isRed(20, 10)", "true"), ("x.arc(20, 20, 0, 0, 7); x.fill(); isClear(20, 20)", "true"),
    ])
    func shapesAreDrawn(code: String, expected: String) {
        #expect(CanvasPage.value("x.beginPath(); \(code)") == expected)
    }

    // The points take the transform of the moment they are added. The line takes the one it is drawn with.
    @Test(arguments: [
        ("x.save(); x.translate(20, 20); x.scale(2, 0.5); x.arc(0, 0, 8, 0, 7); x.restore(); x.fill(); [isRed(6, 20), isClear(20, 26), isClear(4, 4)].join()", "true,true,true"), ("x.moveTo(0, 5); x.translate(0, 20); x.lineTo(40, -15); x.lineWidth = 4; x.stroke(); [isRed(20, 5), isClear(20, 25)].join()", "true,true"),
        ("x.moveTo(5, 10); x.lineTo(5, 30); x.scale(4, 1); x.lineWidth = 2; x.stroke(); [isRed(2, 20), isRed(8, 20), isClear(11, 20)].join()", "true,true,true"), ("x.rect(0, 0, 40, 40); x.scale(0, 0); x.fill(); isClear(20, 20)", "true"),
    ])
    func eachPointKeepsItsTransform(code: String, expected: String) {
        #expect(CanvasPage.value("x.beginPath(); \(code)") == expected)
    }

    @Test(arguments: [
        ("x.arc(1, 1, -1, 0, 1)", "IndexSizeError"), ("x.ellipse(1, 1, 1, -1, 0, 0, 1)", "IndexSizeError"), ("x.arc(1, 1, 1, 0)", "TypeError"), ("x.quadraticCurveTo(1, 1, 1)", "TypeError"), ("x.bezierCurveTo(1)", "TypeError"), ("x.rect(1, 1, 1)", "TypeError"), ("x.arc(NaN, 1, -1, 0, 1)", "none"), ("x.fill('odd')", "TypeError"),
    ])
    func wrongArgumentsAreRefused(code: String, expected: String) {
        #expect(CanvasPage.value("caught(function () { \(code); })") == expected)
    }

    @Test func aNumberThatIsNotFiniteAddsNothing() {
        #expect(CanvasPage.value("x.beginPath(); x.moveTo(0, 20); x.lineTo(NaN, 0); x.arc(Infinity, 0, 5, 0, 1); x.lineTo(40, 20); x.lineWidth = 4; x.stroke(); isRed(20, 20)") == "true")
    }
}
