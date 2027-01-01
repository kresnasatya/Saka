import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

@Suite struct SVGShapeTests {
    private static let black: BrowserColor = SVGTestPixels.black

    // MARK: - rect

    @Test(arguments: [
        #"x="10" y="20" width="20" height="10""#, #"x="25%" y="50%" width="50%" height="25%""#,
        #"x="10px" y="20px" width="20px" height="10px""#, #"style="width:20px" x="10" y="20" height="10""#,
    ])
    func rectFillsItsArea(attributes: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("<rect \(attributes)/>")

        #expect(pixels.matches(Self.black, x: 11, y: 21))
        #expect(pixels.matches(Self.black, x: 28, y: 28))
        #expect(pixels.isClear(x: 8, y: 25))
        #expect(pixels.isClear(x: 20, y: 18))
        #expect(pixels.isClear(x: 20, y: 32))
    }

    @Test func rectStartsAtTheOriginByDefault() throws {
        #expect(try SVGTestPixels.draw(#"<rect width="10" height="10"/>"#).matches(Self.black, x: 1, y: 1))
    }

    // SVG 2 §10.2: one radius sets the other, and both are held to half the side.
    @Test(arguments: [#"rx="20""#, #"ry="20""#, #"rx="20" ry="20""#, #"rx="500""#, #"rx="50%""#])
    func rectCornersAreRounded(attributes: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("<rect width=\"40\" height=\"40\" \(attributes)/>")

        #expect(pixels.isClear(x: 1, y: 1))
        #expect(pixels.isClear(x: 38, y: 38))
        #expect(pixels.matches(Self.black, x: 20, y: 1))
        #expect(pixels.matches(Self.black, x: 20, y: 20))
    }

    @Test(arguments: [#"rx="20" ry="0""#, #"rx="-3""#, #"rx="auto""#])
    func rectCornersStaySquare(attributes: String) throws {
        #expect(try SVGTestPixels.draw("<rect width=\"40\" height=\"40\" \(attributes)/>").matches(Self.black, x: 0, y: 0))
    }

    @Test(arguments: ["", #"width="10""#, #"width="0" height="10""#, #"width="-5" height="10""#, #"width="x" height="10""#])
    func rectWithoutASizeDrawsNothing(attributes: String) throws {
        #expect(try SVGTestPixels.draw("<rect \(attributes)/>").isClear(x: 0, y: 0))
    }

    // MARK: - polygon

    @Test(arguments: ["0,0 40,0 0,40", "0 0 40 0 0 40", "0,0,40,0,0,40", " 0 0\n40 0\t0 40 ", "0 0 40 0 0 40 7", "0 0 40 0 0 40 x"])
    func polygonFillsBetweenItsPoints(points: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("<polygon points=\"\(points)\"/>")

        #expect(pixels.matches(Self.black, x: 5, y: 5))
        #expect(pixels.isClear(x: 35, y: 35))
    }

    @Test(arguments: ["", "x", "5", "5 5", "5 5 9 9"])
    func polygonWithTooFewPointsDrawsNothing(points: String) throws {
        #expect(try SVGTestPixels.draw("<polygon points=\"\(points)\"/><polygon/>").isClear(x: 7, y: 7))
    }

    // MARK: - transform

    @Test(arguments: [
        "translate(20 10)", "translate(20,10)", " translate( 20 , 10 ) ", "translate(20) translate(0 10)", "translate(20),translate(0,10)",
        "matrix(1 0 0 1 20 10)", "scale(2) translate(10 5) scale(.5)", "scale(2 1) translate(10 10) scale(.5 1)",
        "rotate(90) translate(10 -20) rotate(-90)", "rotate(180 15 10) translate(0 0)",
    ])
    func transformsMoveTheShape(transform: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("<rect width=\"10\" height=\"10\" transform=\"\(transform)\"/>")

        #expect(pixels.matches(Self.black, x: 25, y: 15))
        #expect(pixels.isClear(x: 5, y: 5))
    }

    @Test func groupTransformsNest() throws {
        let pixels: PagePixels = try SVGTestPixels.draw(
            #"<g transform="translate(20 0)"><g transform="scale(2)"><rect width="5" height="5" transform="translate(5 5)"/></g></g>"#
        )

        #expect(pixels.matches(Self.black, x: 35, y: 15))
        #expect(pixels.isClear(x: 25, y: 5))
    }

    @Test func skewSlantsTheShape() throws {
        let slantedX: PagePixels = try SVGTestPixels.draw(#"<rect width="10" height="40" transform="skewX(45)"/>"#)
        let slantedY: PagePixels = try SVGTestPixels.draw(#"<rect width="40" height="10" transform="skewY(45)"/>"#)

        #expect(slantedX.matches(Self.black, x: 25, y: 20))
        #expect(slantedX.isClear(x: 5, y: 20))
        #expect(slantedY.matches(Self.black, x: 20, y: 25))
        #expect(slantedY.isClear(x: 20, y: 5))
    }

    @Test(arguments: ["translate(20", "translate(20 10 5)", "translate()", "spin(4)", "matrix(1 0 0 1 20)", "translate(20 10) x", "none", "rotate(9 9)"])
    func aMalformedTransformIsIgnored(transform: String) throws {
        #expect(try SVGTestPixels.draw("<rect width=\"10\" height=\"10\" transform=\"\(transform)\"/>").matches(Self.black, x: 5, y: 5))
    }

    @Test func overflowingTransformsHideTheShape() throws {
        let nested: String = String(repeating: #"<g transform="scale(1e38)">"#, count: 20)
        let source: String = nested + #"<rect width="10" height="10"/>"# + String(repeating: "</g>", count: 20)

        #expect(try SVGTestPixels.draw(source + #"<rect x="20" width="10" height="10"/>"#).matches(Self.black, x: 25, y: 5))
    }

    // MARK: - clip-path

    private static let halves: String = """
        <clipPath id="left"><rect width="20" height="40"/></clipPath>
        <clipPath id="top"><path d="M0 0h40v20H0z"/></clipPath>
        <clipPath id="moved"><polygon transform="translate(20 0)" points="0 0 20 0 20 40 0 40"/></clipPath>
        <clipPath id="empty"/>
        <clipPath id="text"><text>a</text></clipPath>
        <clipPath id="two"><rect width="10" height="40"/><rect x="30" width="10" height="40"/></clipPath>
        """

    @Test(arguments: [#"clip-path="url(#left)""#, #"style="clip-path:url(#left)""#, #"clip-path="url('#left')""#])
    func clippingKeepsTheInside(attribute: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("<rect width=\"40\" height=\"40\" \(attribute)/>\(Self.halves)")

        #expect(pixels.matches(Self.black, x: 10, y: 20))
        #expect(pixels.isClear(x: 30, y: 20))
    }

    @Test func nestedClipsIntersect() throws {
        let pixels: PagePixels = try SVGTestPixels.draw("""
            \(Self.halves)<g clip-path="url(#left)"><g clip-path="url(#top)"><rect width="40" height="40"/></g></g>
            <rect x="30" y="30" width="10" height="10"/>
            """)

        #expect(pixels.matches(Self.black, x: 10, y: 10))
        #expect(pixels.isClear(x: 30, y: 10))
        #expect(pixels.isClear(x: 10, y: 30))
        #expect(pixels.matches(Self.black, x: 35, y: 35))
    }

    @Test func clipsFollowTransforms() throws {
        let moved: PagePixels = try SVGTestPixels.draw("\(Self.halves)<rect width=\"40\" height=\"40\" clip-path=\"url(#moved)\"/>")
        let group: PagePixels = try SVGTestPixels.draw(
            "\(Self.halves)<g transform=\"translate(10 0)\" clip-path=\"url(#left)\"><rect x=\"-10\" width=\"40\" height=\"40\"/></g>"
        )

        #expect(moved.isClear(x: 10, y: 20))
        #expect(moved.matches(Self.black, x: 30, y: 20))
        #expect(group.isClear(x: 5, y: 20))
        #expect(group.matches(Self.black, x: 15, y: 20))
        #expect(group.isClear(x: 35, y: 20))
    }

    @Test func aClipWithTwoShapesKeepsBoth() throws {
        let pixels: PagePixels = try SVGTestPixels.draw("\(Self.halves)<rect width=\"40\" height=\"40\" clip-path=\"url(#two)\"/>")

        #expect(pixels.matches(Self.black, x: 5, y: 20))
        #expect(pixels.isClear(x: 20, y: 20))
        #expect(pixels.matches(Self.black, x: 35, y: 20))
    }

    @Test func absurdlyNestedClipsStayCheap() throws {
        let depth: Int = 50_000
        let source: String = String(repeating: "<g clip-path=\"url(#left)\">", count: depth) + String(repeating: "</g>", count: depth)

        #expect(try SVGTestPixels.draw("\(Self.halves)\(source)<rect width=\"40\" height=\"40\"/>").matches(Self.black, x: 30, y: 20))
    }

    @Test func anEmptyClipHidesButAnUnusableOneIsIgnored() throws {
        func center(_ clip: String) throws -> PagePixels {
            try SVGTestPixels.draw("\(Self.halves)<rect width=\"40\" height=\"40\" clip-path=\"\(clip)\"/>")
        }

        #expect(try center("url(#empty)").isClear(x: 20, y: 20))
        for ignored: String in ["url(#missing)", "url(#text)", "none", "nonsense"] {
            #expect(try center(ignored).matches(Self.black, x: 20, y: 20))
        }
    }

    // MARK: - fill-rule and clip-rule

    private static let ring: String = "M0 0h40v40h-40zM10 10h20v20h-20z"

    @Test(arguments: [
        #"fill-rule="evenodd""#, #"style="fill-rule:evenodd""#, #"fill-rule="EvenOdd""#, #"fill-rule="evenodd" transform="scale(1)""#,
        #"fill-rule="evenodd" fill="url(#black)""#,
    ])
    func evenOddLeavesTheHoleOpen(attributes: String) throws {
        let gradient: String = #"<linearGradient id="black"><stop/><stop offset="1"/></linearGradient>"#
        let pixels: PagePixels = try SVGTestPixels.draw("\(gradient)<path \(attributes) d=\"\(Self.ring)\"/>")

        #expect(pixels.matches(Self.black, x: 5, y: 20))
        #expect(pixels.isClear(x: 20, y: 20))
    }

    @Test func fillRuleIsInheritedAndCanBeReset() throws {
        func center(_ rule: String) throws -> PagePixels {
            try SVGTestPixels.draw("<g fill-rule=\"evenodd\"><path \(rule) d=\"\(Self.ring)\"/></g>")
        }

        #expect(try center("").isClear(x: 20, y: 20))
        #expect(try center("fill-rule=\"nonsense\"").isClear(x: 20, y: 20))
        #expect(try center("fill-rule=\"nonzero\"").matches(Self.black, x: 20, y: 20))
    }

    @Test(arguments: [("clip-rule", true), ("fill-rule", false)])
    func clipRuleDecidesTheHoleOfAClip(name: String, isOpen: Bool) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("""
            <clipPath id="ring"><path \(name)="evenodd" d="\(Self.ring)"/></clipPath>
            <rect width="40" height="40" clip-path="url(#ring)"/>
            """)

        #expect(pixels.matches(Self.black, x: 5, y: 20))
        #expect(pixels.isClear(x: 20, y: 20) == isOpen)
    }
}
