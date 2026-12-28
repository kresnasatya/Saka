import Testing

@testable import Engine
@testable import TestSupport

// Geometry Interfaces 1 §5 and §6
@Suite(.serialized)
@MainActor
struct DOMMatrixTests {
    @Test(arguments: [
        ("String(new DOMMatrix())", "matrix(1, 0, 0, 1, 0, 0)"), ("var m = new DOMMatrix([1, 2, 3, 4, 5, 6]); [m.a, m.b, m.c, m.d, m.e, m.f, m.m11, m.m12, m.m21, m.m22, m.m41, m.m42, m.m33, m.m44, m.is2D, m.isIdentity].join()", "1,2,3,4,5,6,1,2,3,4,5,6,1,1,true,false"),
        ("var m = new DOMMatrix([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 7, 8, 9, 1]); [m.is2D, m.m43, String(m)].join('|')", "false|9|matrix3d(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 7, 8, 9, 1)"), ("[caught(function () { new DOMMatrix([1, 2]); }), caught(function () { DOMMatrix(); })].join()", "TypeError,TypeError"),
        ("String(new DOMMatrix('translate(10px, 5px) scale(2)'))", "matrix(2, 0, 0, 2, 10, 5)"), ("String(new DOMMatrix('matrix(1, 2, 3, 4, 5, 6)'))", "matrix(1, 2, 3, 4, 5, 6)"), ("String(new DOMMatrix('none')) + new DOMMatrix('').isIdentity", "matrix(1, 0, 0, 1, 0, 0)true"),
        ("var m = new DOMMatrix('rotate(90deg)'); [near(m.a, 0), near(m.b, 1), near(m.c, -1)].join()", "true,true,true"), ("near(new DOMMatrix('rotate(0.25turn)').b, 1) && near(new DOMMatrix('rotate(100grad)').b, 1) && near(new DOMMatrix('rotate(' + Math.PI / 2 + 'rad)').b, 1)", "true"),
        ("new DOMMatrix('translateZ(4px)').is2D", "false"), ("['nope(1)', 'translate(10%)', 'scale()', 'rotate(5)', 'translate(1em)', 'scale(1'].map(function (t) { return caught(function () { new DOMMatrix(t); }); }).join()", "SyntaxError,SyntaxError,SyntaxError,SyntaxError,SyntaxError,SyntaxError"),
        ("var m = DOMMatrix.fromMatrix({ a: 2, f: 3 }); [String(m), m instanceof DOMMatrix, DOMMatrixReadOnly.fromMatrix(m) instanceof DOMMatrix].join('|')", "matrix(2, 0, 0, 1, 0, 3)|true|false"), ("[caught(function () { DOMMatrix.fromMatrix({ a: 1, m11: 2 }); }), caught(function () { DOMMatrix.fromMatrix({ m13: 1, is2D: true }); }), DOMMatrix.fromMatrix({ m13: 1 }).is2D].join()", "TypeError,TypeError,false"),
        ("String(DOMMatrix.fromFloat32Array(new Float32Array([1, 0, 0, 1, 5, 6]))) + new DOMMatrix([1, 2, 3, 4, 5, 6]).toFloat64Array().length", "matrix(1, 0, 0, 1, 5, 6)16"), ("WebKitCSSMatrix === DOMMatrix", "true"),
    ])
    func aMatrixIsMade(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test(arguments: [
        ("new DOMMatrix().translate(10, 5).scale(2)", "matrix(2, 0, 0, 2, 10, 5)"), ("new DOMMatrix().scale(2).translate(10, 5)", "matrix(2, 0, 0, 2, 20, 10)"), ("new DOMMatrix().scale(2, 3)", "matrix(2, 0, 0, 3, 0, 0)"), ("new DOMMatrix().scale(2, 2, 1, 10, 10)", "matrix(2, 0, 0, 2, -10, -10)"),
        ("new DOMMatrix([1, 2, 3, 4, 5, 6]).multiply(new DOMMatrix([7, 8, 9, 10, 11, 12]))", "matrix(31, 46, 39, 58, 52, 76)"), ("new DOMMatrix([1, 2, 3, 4, 5, 6]).multiply({ a: 2 })", "matrix(2, 4, 3, 4, 5, 6)"), ("new DOMMatrix([2, 0, 0, 4, 6, 8]).inverse()", "matrix(0.5, 0, 0, 0.25, -3, -2)"),
        ("new DOMMatrix([1, 2, 3, 4, 5, 6]).flipX()", "matrix(-1, -2, 3, 4, 5, 6)"), ("new DOMMatrix([1, 2, 3, 4, 5, 6]).flipY()", "matrix(1, 2, -3, -4, 5, 6)"), ("var m = new DOMMatrix(), n = m.translateSelf(3, 4).scaleSelf(2); if (m !== n) throw 1; m", "matrix(2, 0, 0, 2, 3, 4)"),
        ("new DOMMatrix([1, 0, 0, 1, 5, 6]).preMultiplySelf(new DOMMatrix([2, 0, 0, 2, 0, 0]))", "matrix(2, 0, 0, 2, 10, 12)"), ("new DOMMatrix([5, 5, 5, 5, 5, 5]).setMatrixValue('scale(3)')", "matrix(3, 0, 0, 3, 0, 0)"),
    ])
    func matricesAreCombined(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test(arguments: [
        ("var m = new DOMMatrix().rotate(90); near(m.a, 0) && near(m.b, 1) && near(m.c, -1) && m.is2D", "true"), ("var m = new DOMMatrix().rotate(90, 0, 0); near(m.m22, 0) && near(m.m23, 1) && !m.is2D", "true"), ("var m = new DOMMatrix().rotateAxisAngle(0, 0, 5, 90); near(m.b, 1)", "true"),
        ("near(new DOMMatrix().rotateFromVector(1, 1).b, Math.SQRT1_2)", "true"), ("near(new DOMMatrix().skewX(45).c, 1) && near(new DOMMatrix().skewY(45).b, 1)", "true"), ("var m = new DOMMatrix([1, 1, 1, 1, 0, 0]).inverse(); isNaN(m.a) && isNaN(m.m44) && !m.is2D", "true"),
        ("var m = new DOMMatrix().translate(1, 2, 3).rotate(20, 30, 40).scale(2, 3, 4), i = m.multiply(m.inverse()); Array.from(i.toFloat64Array()).every(function (v, n) { return near(v, n % 5 === 0 ? 1 : 0); })", "true"), ("var m = new DOMMatrix(); m.a = 5; m.m42 = 7; m.f + ',' + m.m11", "7,5"), ("var m = new DOMMatrix(); m.m13 = 1; m.is2D", "false"),
        ("var m = new DOMMatrixReadOnly([1, 2, 3, 4, 5, 6]); m.a = 9; m.a + String('translateSelf' in m)", "1false"), ("var m = new DOMMatrix([NaN, 0, 0, 1, 0, 0]); caught(function () { String(m); })", "InvalidStateError"), ("JSON.stringify(new DOMMatrix([1, 2, 3, 4, 5, 6])).slice(0, 34)", "{\"a\":1,\"b\":2,\"c\":3,\"d\":4,\"e\":5,\"f\""),
    ])
    func matricesTurnAndInvert(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    @Test(arguments: [
        ("var p = new DOMPoint(1, 2); [p.x, p.y, p.z, p.w, p instanceof DOMPointReadOnly].join()", "1,2,0,1,true"), ("var p = new DOMMatrix([2, 0, 0, 3, 10, 20]).transformPoint({ x: 1, y: 1 }); [p.x, p.y, p instanceof DOMPoint].join()", "12,23,true"),
        ("var p = new DOMPoint(1, 1).matrixTransform({ e: 5 }); [p.x, p.y].join()", "6,1"), ("JSON.stringify(DOMPoint.fromPoint({ x: 4 }))", "{\"x\":4,\"y\":0,\"z\":0,\"w\":1}"), ("var p = new DOMPoint(); p.x = '3'; p.x", "3"),
    ])
    func pointsAreMoved(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }

    // HTML §4.12.5.1.8
    @Test(arguments: [
        ("x.translate(3, 4); x.scale(2, 2); [String(x.getTransform()), x.getTransform() instanceof DOMMatrix].join('|')", "matrix(2, 0, 0, 2, 3, 4)|true"), ("x.translate(3, 4); var m = x.getTransform(); m.e = 99; x.getTransform().e", "3"), ("x.setTransform(new DOMMatrix([1, 0, 0, 1, 7, 8])); x.getTransform().f", "8"),
        ("x.setTransform({ a: 3 }); x.getTransform().a", "3"), ("x.translate(1, 1); x.setTransform(); x.getTransform().isIdentity", "true"), ("x.setTransform(1, 2, 3, 4, 5, 6); String(x.getTransform())", "matrix(1, 2, 3, 4, 5, 6)"),
    ])
    func theCanvasGivesItsTransform(code: String, expected: String) {
        #expect(CanvasPage.value(code) == expected)
    }
}
