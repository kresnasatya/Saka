import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

@Suite struct SVGGradientTests {
    static let red: BrowserColor = SVGTestPixels.red
    static let blue: BrowserColor = SVGTestPixels.blue
    static let stops: String = #"<stop stop-color="red"/><stop offset="1" stop-color="blue"/>"#
    static let hardStops: String =
        #"<stop offset=".5" stop-color="red"/><stop offset=".5" stop-color="blue"/>"#

    private func fill(_ gradient: String, shape: String = #"<rect width="40" height="40" fill="url(#g)"/>"#) throws -> PagePixels {
        try SVGTestPixels.draw(shape + "<defs>\(gradient)</defs>")
    }

    // MARK: - Linear

    // SVG 2 §14.2.2.1: by default the gradient runs from the left to the right of the shape's box.
    @Test func linearRunsLeftToRight() throws {
        let pixels: PagePixels = try fill("<linearGradient id=\"g\">\(Self.stops)</linearGradient>")

        #expect(pixels.matches(Self.red, x: 0, y: 20))
        #expect(pixels.matches(BrowserColor(red: 0.5, green: 0, blue: 0.5), x: 20, y: 20))
        #expect(pixels.matches(Self.blue, x: 39, y: 20))
    }

    @Test(arguments: [
        #"x1="0" y1="0" x2="0" y2="1""#, #"x1="0%" y1="0%" x2="0%" y2="100%""#, #"gradientTransform="rotate(90)""#,
        #"gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="40""#, #"gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0%" y2="100%""#,
        #"gradientUnits="userSpaceOnUse" x1="-100" y1="-40" x2="-100" y2="0" gradientTransform="translate(0 40)""#,
    ])
    func linearCanRunDownwards(attributes: String) throws {
        let pixels: PagePixels = try fill("<linearGradient id=\"g\" \(attributes)>\(Self.hardStops)</linearGradient>")

        #expect(pixels.matches(Self.red, x: 5, y: 10))
        #expect(pixels.matches(Self.red, x: 35, y: 10))
        #expect(pixels.matches(Self.blue, x: 5, y: 30))
        #expect(pixels.matches(Self.blue, x: 35, y: 30))
    }

    @Test func boxUnitsFollowTheShapeNotTheImage() throws {
        let gradient: String = "<linearGradient id=\"g\">\(Self.hardStops)</linearGradient>"
        let rect: PagePixels = try fill(gradient, shape: #"<rect x="20" width="20" height="40" fill="url(#g)"/>"#)
        let moved: PagePixels = try fill(gradient, shape: #"<rect transform="translate(20 0)" width="20" height="40" fill="url(#g)"/>"#)

        for pixels: PagePixels in [rect, moved] {
            #expect(pixels.matches(Self.red, x: 25, y: 20))
            #expect(pixels.matches(Self.blue, x: 35, y: 20))
        }
    }

    // SVG 2 §8.10: the box holds the curve itself, not its control points.
    @Test func boxUnitsUseTheCurveNotItsControlPoints() throws {
        let gradient: String = #"<linearGradient id="g" x2="0" y2="1">\#(Self.hardStops)</linearGradient>"#
        let pixels: PagePixels = try fill(gradient, shape: #"<path d="M0 0C0 40 40 40 40 0z" fill="url(#g)"/>"#)

        #expect(pixels.matches(Self.red, x: 20, y: 13))
        #expect(pixels.matches(Self.blue, x: 20, y: 17))
    }

    @Test func aFlatShapeHasNoBoxToFill() throws {
        let pixels: PagePixels = try fill(
            "<linearGradient id=\"g\">\(Self.stops)</linearGradient>", shape: #"<path d="M0 5h40" fill="url(#g)"/>"#
        )

        #expect(pixels.isClear(x: 20, y: 5))
    }

    // MARK: - Radial

    @Test(arguments: [
        "", #"cx=".5" cy="50%" r="50%""#, #"gradientUnits="userSpaceOnUse" cx="20" cy="20" r="20""#,
        #"gradientUnits="userSpaceOnUse" cx="0" cy="0" r="1" gradientTransform="matrix(20 0 0 20 20 20)""#,
    ])
    func radialSpreadsFromTheCenter(attributes: String) throws {
        let pixels: PagePixels = try fill("<radialGradient id=\"g\" \(attributes)>\(Self.hardStops)</radialGradient>")

        #expect(pixels.matches(Self.red, x: 20, y: 20))
        #expect(pixels.matches(Self.red, x: 27, y: 20))
        #expect(pixels.matches(Self.blue, x: 32, y: 20))
        #expect(pixels.matches(Self.blue, x: 1, y: 1))
    }

    @Test func radialStretchesWithTheShape() throws {
        let gradient: String = "<radialGradient id=\"g\">\(Self.hardStops)</radialGradient>"
        let pixels: PagePixels = try fill(gradient, shape: #"<rect width="40" height="10" fill="url(#g)"/>"#)

        #expect(pixels.matches(Self.red, x: 28, y: 5))
        #expect(pixels.matches(Self.blue, x: 20, y: 9))
    }

    @Test func aFocalPointMovesTheStart() throws {
        let pixels: PagePixels = try fill("<radialGradient id=\"g\" fx=\"0.1\">\(Self.stops)</radialGradient>")

        #expect(pixels.color(x: 4, y: 20).red > 0.9)
        #expect(pixels.color(x: 20, y: 20).red < 0.7)
    }

    // MARK: - Stops

    @Test(arguments: [
        ("", nil), (#"<stop offset="1" stop-color="red"/>"#, red), (#"<stop offset="0.9" stop-color="red"/><stop offset="0.1" stop-color="red"/>"#, red),
        (#"<stop offset="-5" stop-color="red"/><stop offset="x" stop-color="red"/>"#, red), (#"<stop style="stop-color:red"/>"#, red),
        (#"<stop class="r"/>"#, red), (#"<stop offset="100%" stop-color="nonsense"/>"#, SVGTestPixels.black),
    ])
    func stopsDecideTheColor(stops: String, expected: BrowserColor?) throws {
        let pixels: PagePixels = try fill("<style>.r{stop-color:red}</style><linearGradient id=\"g\">\(stops)</linearGradient>")

        if let expected: BrowserColor {
            #expect(pixels.matches(expected, x: 20, y: 20))
        } else {
            #expect(pixels.isClear(x: 20, y: 20))
        }
    }

    // SVG 2 §14.2.4.3: an offset smaller than the one before it is raised to match.
    @Test func offsetsNeverGoBack() throws {
        let pixels: PagePixels = try fill(
            #"<linearGradient id="g"><stop offset=".5" stop-color="red"/><stop offset=".2" stop-color="blue"/></linearGradient>"#
        )

        #expect(pixels.matches(Self.red, x: 15, y: 20))
        #expect(pixels.matches(Self.blue, x: 25, y: 20))
    }

    @Test func opacityComesFromTheStopAndTheShape() throws {
        let stops: String = #"<stop stop-opacity="0.5"/><stop offset="1" style="stop-opacity:50%"/>"#
        let gradient: String = "<linearGradient id=\"g\">\(stops)</linearGradient>"

        #expect(abs(try fill(gradient).color(x: 20, y: 20).alpha - 0.5) < 0.02)
        let faded: PagePixels = try fill(gradient, shape: #"<rect width="40" height="40" fill="url(#g)" opacity="0.5"/>"#)
        #expect(abs(faded.color(x: 20, y: 20).alpha - 0.25) < 0.02)
    }

    // SVG 2 §14.2.2.2: a linear gradient without a length paints its last color.
    @Test(arguments: [
        #"<linearGradient id="g" x1=".5" x2=".5">\#(stops)</linearGradient>"#, #"<radialGradient id="g" r="0">\#(stops)</radialGradient>"#,
    ])
    func aGradientWithoutALengthIsItsLastColor(gradient: String) throws {
        #expect(try fill(gradient).matches(Self.blue, x: 5, y: 20))
    }

    // MARK: - References

    @Test(arguments: ["href", "xlink:href"])
    func templatesLendStopsAndAttributes(name: String) throws {
        let pixels: PagePixels = try fill("""
            <linearGradient id="g" \(name)="#b"/><linearGradient id="b" x2="0" \(name)="#c"/>
            <linearGradient id="c" x2="1" y2="1">\(Self.hardStops)</linearGradient>
            """)

        #expect(pixels.matches(Self.red, x: 35, y: 10))
        #expect(pixels.matches(Self.blue, x: 5, y: 30))
    }

    @Test(arguments: [
        ##"<linearGradient id="g" href="#g"/>"##, ##"<linearGradient id="g" href="#b"/><linearGradient id="b" href="#g"/>"##,
        ##"<linearGradient id="g" href="#missing"/>"##, #"<pattern id="g"/>"#, #"<linearGradient id="G"><stop/></linearGradient>"#,
        #"<linearGradient id="g" gradientTransform="scale(0)"><stop/><stop offset="1"/></linearGradient>"#,
    ])
    func unusableGradientsPaintNothing(gradient: String) throws {
        #expect(try fill(gradient).isClear(x: 20, y: 20))
    }

    @Test func aMissingGradientUsesTheFallback() throws {
        #expect(try fill("", shape: #"<rect width="40" height="40" fill="url(#no) red"/>"#).matches(Self.red, x: 20, y: 20))
    }

    @Test(arguments: [#"<g fill="url(#Mixed-1)">"#, #"<g class="m">"#, #"<g fill="url('#Mixed-1')">"#])
    func anInheritedGradientFitsEachShape(group: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("""
            <style>.m{fill:url(#Mixed-1)}</style>\(group)<rect width="20" height="40"/><rect x="20" width="20" height="40"/></g>
            <linearGradient id="Mixed-1">\(Self.hardStops)</linearGradient>
            """)

        #expect(pixels.matches(Self.red, x: 5, y: 20))
        #expect(pixels.matches(Self.blue, x: 15, y: 20))
        #expect(pixels.matches(Self.red, x: 25, y: 20))
        #expect(pixels.matches(Self.blue, x: 35, y: 20))
    }
}
