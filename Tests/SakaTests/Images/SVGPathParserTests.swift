import Foundation
import Testing

@testable import Engine

@Suite struct SVGPathParserTests {
    @Test(arguments: [
        "M10 20L30 40", "M10,20 L30,40", "M10 20 30 40", "m10 20 20 20", "M10 20l20 20", " \n M 10 20 \t L 30 40 ",
        "M1e1 2.0e+1L30 40",
    ])
    func spellingsOfTheSameLine(data: String) {
        #expect(elements(data) == [.move(to: point(10, 20)), .line(to: point(30, 40))])
    }

    @Test func numbersNeedNoSeparatorWhenTheNextOneIsUnambiguous() {
        #expect(elements("M.5.25-1-2") == [.move(to: point(0.5, 0.25)), .line(to: point(-1, -2))])
    }

    @Test func horizontalAndVerticalLinesKeepTheOtherCoordinate() {
        #expect(elements("M1 2H5V6h-1v-1") == [
            .move(to: point(1, 2)), .line(to: point(5, 2)), .line(to: point(5, 6)),
            .line(to: point(4, 6)), .line(to: point(4, 5)),
        ])
    }

    @Test func closingReturnsToTheStartOfTheSubpath() {
        #expect(elements("M1 1h4v4zl1 1") == [
            .move(to: point(1, 1)), .line(to: point(5, 1)), .line(to: point(5, 5)), .close, .line(to: point(2, 2)),
        ])
    }

    // MARK: - Curves

    @Test func relativeCubicPointsAllStartFromTheCurrentPoint() {
        #expect(elements("M10 10c1 2 3 4 5 6") == [
            .move(to: point(10, 10)), .curve(to: point(15, 16), control1: point(11, 12), control2: point(13, 14)),
        ])
    }

    // SVG 2 §9.5.2
    @Test func smoothCubicMirrorsTheControlPointOfACubic() {
        #expect(elements("M0 0C0 0 6 8 10 10S20 20 30 30").last
            == .curve(to: point(30, 30), control1: point(14, 12), control2: point(20, 20)))
    }

    // SVG 2 §9.3.6: without a previous cubic, the first control point is the current point.
    @Test(arguments: ["M0 0L10 10S20 20 30 30", "M0 0Q5 0 10 10S20 20 30 30"])
    func smoothCubicStartsAtTheCurrentPointAfterAnythingElse(data: String) {
        #expect(elements(data).last
            == .curve(to: point(30, 30), control1: point(10, 10), control2: point(20, 20)))
    }

    @Test func quadraticBecomesTheSameCurveAsACubic() {
        #expect(elements("M0 0Q3 6 6 0").last
            == .curve(to: point(6, 0), control1: point(2, 4), control2: point(4, 4)))
    }

    @Test func smoothQuadraticMirrorsTheControlPoint() {
        #expect(elements("M0 0Q3 6 6 0T12 0").last
            == .curve(to: point(12, 0), control1: point(8, -4), control2: point(10, -4)))
    }

    // MARK: - Arcs

    @Test func halfCircleArcGoesThroughItsTopOrBottom() throws {
        let top: BrowserPath.Element = elements("M0 0A5 5 0 0 1 10 0")[1]
        let bottom: BrowserPath.Element = elements("M0 0A5 5 0 0 0 10 0")[1]

        expectCurve(top, endsAt: point(5, -5))
        expectCurve(bottom, endsAt: point(5, 5))
    }

    @Test func arcFlagsNeedNoSeparator() {
        #expect(elements("M0 0a5 5 0 0110 0") == elements("M0 0a5 5 0 0 1 10 0"))
        #expect(elements("M0 0a5 5 0 0110 0").count > 1)
    }

    // SVG 2 §9.5.1
    @Test func radiiTooSmallToReachAreScaledUp() {
        expectCurve(elements("M0 0A1 1 0 0 1 10 0")[1], endsAt: point(5, -5))
    }

    // SVG 2 §9.5.1
    @Test func degenerateArcsAreLinesOrNothing() {
        #expect(elements("M0 0A0 5 0 0 1 10 0") == [.move(to: .zero), .line(to: point(10, 0))])
        #expect(elements("M0 0A5 5 0 0 1 0 0") == [.move(to: .zero)])
        #expect(elements("M0 0A1e-300 1e-300 0 0 1 10 0") == [.move(to: .zero), .line(to: point(10, 0))])
    }

    // MARK: - Malformed data

    // SVG 2 §9.5.4
    @Test(arguments: [
        "M0 0L1 1X", "M0 0L1 1 2", "M0 0L1 1 L", "M0 0L1 1,", "M0 0L1 1L,2 2", "M0 0L1 1L1e999 0", "M0 0L1 1A5 5 0 2 1 9 9",
        "M0 0L1 1L-", "M0 0L1 1L.", "M0 0L1 1é",
    ])
    func drawingStopsAtTheFirstError(data: String) {
        #expect(elements(data) == [.move(to: .zero), .line(to: point(1, 1))])
    }

    @Test(arguments: ["", "   ", "none", "L1 1", "5 5", ",M0 0", "M", "M1"])
    func dataWithoutAValidStartDrawsNothing(data: String) {
        #expect(elements(data).isEmpty)
    }

    // MARK: - Helpers

    private func elements(_ data: String) -> [BrowserPath.Element] {
        SVGPathParser.parse(data).elements
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> Point {
        Point(x: x, y: y)
    }

    private func expectCurve(_ element: BrowserPath.Element, endsAt expected: Point) {
        guard case .curve(let end, _, _) = element else {
            Issue.record("expected a curve, got \(element)")
            return
        }
        #expect(abs(end.x - expected.x) < 1e-9)
        #expect(abs(end.y - expected.y) < 1e-9)
    }
}
