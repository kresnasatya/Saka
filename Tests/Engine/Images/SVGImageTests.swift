import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

@Suite struct SVGImageTests {
    private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    private static let blue: BrowserColor = BrowserColor(red: 0, green: 0, blue: 1)
    private static let black: BrowserColor = BrowserColor(red: 0, green: 0, blue: 0)

    // MARK: - Size

    @Test(arguments: [
        (#"width="40" height="20""#, 40, 20),
        (#"width="40px" height="20px" viewBox="0 0 1 1""#, 40, 20),
        (#"width="1in" height="72pt""#, 96, 96),
        (#"width="231.979" height="34.02""#, 232, 34),
        (#"width="50" viewBox="0 0 100 200""#, 50, 100),
        (#"height="50" viewBox="0 0 100 200""#, 25, 50),
        (#"viewBox="0 0 600 100""#, 300, 50),
        (#"viewBox="0 0 100 100""#, 150, 150),
        (#"width="100%" height="100%" viewBox="0,0,600,100""#, 300, 50),
        (#"width="50""#, 50, 150),
        ("", 300, 150),
        (#"width="-5" height="abc""#, 300, 150),
        (#"viewBox="0 0 -10 10""#, 300, 150),
        (#"viewBox="0 0 10""#, 300, 150),
        (#"width="0.2" height="0.2""#, 1, 1),
    ])
    func naturalSize(attributes: String, width: Int, height: Int) throws {
        let image: SVGImage = try #require(Self.image("<svg \(attributes)></svg>"))

        #expect(image.width == width)
        #expect(image.height == height)
    }

    @Test func enormousSizesDoNotOverflow() throws {
        let image: SVGImage = try #require(Self.image(#"<svg width="1e38" height="1e38"><path d="M0 0h1e38v1e38z"/></svg>"#))

        #expect(image.width > 0)
        #expect(image.height > 0)
    }

    // MARK: - viewBox

    @Test func viewBoxMovesAndScalesTheDrawing() throws {
        let pixels: PagePixels = try Self.pixels(
            #"<svg width="40" height="40" viewBox="100 200 4 4"><path fill="red" d="M102 200h2v4h-2z"/></svg>"#
        )

        #expect(pixels.isClear(x: 10, y: 20))
        #expect(pixels.matches(Self.red, x: 30, y: 20))
        #expect(pixels.matches(Self.red, x: 38, y: 38))
    }

    // SVG 2 §8.7: the default is "xMidYMid meet".
    @Test func viewBoxKeepsItsShapeInAWiderRect() throws {
        let pixels: PagePixels = try Self.pixels(
            #"<svg viewBox="0 0 10 10"><path fill="red" d="M0 0h10v10H0z"/></svg>"#,
            in: Rect(left: 0, top: 10, right: 40, bottom: 30)
        )

        #expect(pixels.isClear(x: 5, y: 20))
        #expect(pixels.matches(Self.red, x: 11, y: 11))
        #expect(pixels.matches(Self.red, x: 28, y: 28))
        #expect(pixels.isClear(x: 35, y: 20))
    }

    @Test func withoutAViewBoxTheDrawingScalesWithTheImage() throws {
        let pixels: PagePixels = try Self.pixels(
            #"<svg width="10" height="10"><path fill="red" d="M5 0h5v10h-5z"/></svg>"#
        )

        #expect(pixels.isClear(x: 15, y: 20))
        #expect(pixels.matches(Self.red, x: 35, y: 35))
    }

    @Test func drawingOutsideTheImageIsCutOff() throws {
        let pixels: PagePixels = try Self.pixels(
            #"<svg viewBox="0 0 10 10"><path fill="red" d="M-50-50h200v200h-200z"/></svg>"#,
            in: Rect(left: 10, top: 10, right: 30, bottom: 30)
        )

        #expect(pixels.matches(Self.red, x: 20, y: 20))
        #expect(pixels.isClear(x: 5, y: 20))
        #expect(pixels.isClear(x: 20, y: 35))
    }

    // SVG 2 §8.6: a zero width or height disables rendering.
    @Test(arguments: [#"viewBox="0 0 0 10""#, #"width="0" height="10""#])
    func zeroSizedDrawingsAreBlank(attributes: String) throws {
        let pixels: PagePixels = try Self.pixels("<svg \(attributes)><path d=\"M0 0h99v99H0z\"/></svg>")

        #expect(pixels.isClear(x: 20, y: 20))
    }

    // MARK: - fill

    @Test(arguments: [
        ("", black),
        (#"fill="blue""#, blue),
        (##"fill="#00F""##, blue),
        (#"fill=" BLUE ""#, blue),
        (#"fill='&#x23;00f'"#, blue),
        (#"style="stroke: red; fill: blue""#, blue),
        (#"fill="red" style="fill:blue;""#, blue),
        (#"fill="currentColor""#, black),
        (#"fill="nonsense""#, black),
        (#"fill="url(#missing) blue""#, blue),
    ])
    func pathFill(attributes: String, expected: BrowserColor) throws {
        let pixels: PagePixels = try Self.pixels(Self.square(path: attributes))

        #expect(pixels.matches(expected, x: 20, y: 20))
    }

    @Test(arguments: [#"fill="none""#, #"fill="transparent""#, #"fill="url(#missing)""#, #"fill="url(#missing) none""#])
    func pathsWithoutAPaintAreInvisible(attributes: String) throws {
        #expect(try Self.pixels(Self.square(path: attributes)).isClear(x: 20, y: 20))
    }

    @Test func fillIsInheritedThroughGroups() throws {
        let pixels: PagePixels = try Self.pixels("""
            <svg viewBox="0 0 4 1" fill="none">
              <g fill="red"><g><path d="M0 0h1v1H0z"/></g><path fill="inherit" d="M1 0h1v1H1z"/><g fill="blue"/></g>
              <g fill="blue"><path d="M2 0h1v1H2z"/></g>
              <path d="M3 0h1v1H3z"/>
            </svg>
            """, in: Rect(left: 0, top: 0, right: 40, bottom: 10))

        #expect(pixels.matches(Self.red, x: 5, y: 5))
        #expect(pixels.matches(Self.red, x: 15, y: 5))
        #expect(pixels.matches(Self.blue, x: 25, y: 5))
        #expect(pixels.isClear(x: 35, y: 5))
    }

    @Test func laterPathsCoverEarlierOnes() throws {
        let pixels: PagePixels = try Self.pixels(
            #"<svg viewBox="0 0 1 1"><path fill="red" d="M0 0h1v1H0z"/><path fill="blue" d="M0 0h1v1H0z"/></svg>"#
        )

        #expect(pixels.matches(Self.blue, x: 20, y: 20))
    }

    @Test(arguments: ["defs", "clipPath", "mask", "symbol", "pattern", "unknown"])
    func pathsInsideOtherElementsAreNotDrawn(container: String) throws {
        let pixels: PagePixels = try Self.pixels("""
            <svg viewBox="0 0 2 1"><\(container)><g><path d="M0 0h2v1H0z"/></g></\(container)>\
            <path fill="red" d="M1 0h1v1H1z"><title>right half</title></path></svg>
            """, in: Rect(left: 0, top: 0, right: 40, bottom: 20))

        #expect(pixels.isClear(x: 10, y: 10))
        #expect(pixels.matches(Self.red, x: 30, y: 10))
    }

    // MARK: - Cropping

    @Test func croppingShowsOnlyTheChosenArea() throws {
        let image: SVGImage = try #require(Self.image("""
            <svg width="20" height="10" viewBox="0 0 2 1"><path fill="red" d="M0 0h1v1H0z"/><path fill="blue" d="M1 0h1v1H1z"/></svg>
            """))
        let right: any BrowserImage = try #require(image.cropped(to: Rect(left: 10, top: 0, right: 50, bottom: 10)))
        let pixels: PagePixels = Self.pixels(of: right, in: Rect(left: 0, top: 0, right: 40, bottom: 40))

        #expect(right.width == 10)
        #expect(right.height == 10)
        #expect(pixels.matches(Self.blue, x: 2, y: 20))
        #expect(pixels.matches(Self.blue, x: 38, y: 20))
        #expect(right.cropped(to: Rect(left: 0, top: 0, right: 5, bottom: 5))?.width == 5)
    }

    @Test(arguments: [
        Rect(left: 50, top: 50, right: 60, bottom: 60),
        Rect(left: 5, top: 5, right: 5, bottom: 5),
        Rect(left: .nan, top: .nan, right: .nan, bottom: .nan),
    ])
    func croppingNothingGivesNoImage(area: Rect) throws {
        let image: SVGImage = try #require(Self.image(#"<svg width="20" height="10"/>"#))

        #expect(image.cropped(to: area) == nil)
    }

    // MARK: - Malformed files

    @Test(arguments: [
        "", "not xml", "<html></html>", "<svg", "<svg>", "<svg><g></svg>", "<svg><path d=\"M0 0", "<svg width=40></svg>",
        "<svg><!-- open </svg>", "<g><svg/></g>",
    ])
    func brokenFilesAreNotImages(source: String) {
        #expect(Self.image(source) == nil)
    }

    @Test func deepNestingIsFine() throws {
        let depth: Int = 100_000
        let source: String = "<svg viewBox=\"0 0 1 1\">" + String(repeating: "<g>", count: depth)
            + #"<path fill="red" d="M0 0h1v1H0z"/>"# + String(repeating: "</g>", count: depth) + "</svg>"

        #expect(try Self.pixels(source).matches(Self.red, x: 20, y: 20))
    }

    // MARK: - Helpers

    private static func square(path attributes: String) -> String {
        "<svg viewBox=\"0 0 1 1\"><path \(attributes) d=\"M0 0h1v1H0z\"/></svg>"
    }

    private static func image(_ source: String) -> SVGImage? {
        SVGImage(data: Data(source.utf8))
    }

    private static func pixels(
        _ source: String, in rect: Rect = Rect(left: 0, top: 0, right: 40, bottom: 40)
    ) throws -> PagePixels {
        pixels(of: try #require(image(source)), in: rect)
    }

    private static func pixels(of image: any BrowserImage, in rect: Rect) -> PagePixels {
        PagePixels([.image(image: image, rendering: .auto, rect: rect, version: 0)], width: 40, height: 40)
    }
}
