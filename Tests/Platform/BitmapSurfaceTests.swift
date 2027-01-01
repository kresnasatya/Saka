import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

@Suite struct BitmapSurfaceTests {
    private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    private static let blue: BrowserColor = BrowserColor(red: 0, green: 0, blue: 1)

    @Test func scaleMultipliesThePixelSize() throws {
        let surface: any BitmapSurface = try Self.surface(scale: 2)
        let image: any BrowserImage = try #require(surface.makeImage())
        #expect(image.width == 40)
        #expect(image.height == 40)
    }

    @Test(arguments: [Size(width: 0, height: 10), Size(width: 10, height: 0), Size(width: -5, height: 10)])
    func sizeWithoutAreaHasNoSurface(size: Size) {
        #expect(PlatformServices.backend.makeBitmapSurface(size: size, target: RasterTarget(scale: 1)) == nil)
    }

    @Test func imageDoesNotChangeWhenDrawingContinues() throws {
        let surface: any BitmapSurface = try Self.surface()
        let page: Rect = Rect(left: 0, top: 0, right: 20, bottom: 20)
        surface.renderer.fillRect(page, color: Self.red)
        let before: any BrowserImage = try #require(surface.makeImage())
        surface.renderer.fillRect(page, color: Self.blue)
        let after: any BrowserImage = try #require(surface.makeImage())

        #expect(Self.pixels(before).matches(Self.red, x: 10, y: 10))
        #expect(Self.pixels(after).matches(Self.blue, x: 10, y: 10))
    }

    @Test func transformAndPaintEndWithTheSavedState() throws {
        let surface: any BitmapSurface = try Self.surface()
        let renderer: any Renderer = surface.renderer
        let square: BrowserPath = BrowserPath(rect: Rect(left: 0, top: 0, right: 5, bottom: 5))
        renderer.saveState()
        renderer.concatenate(AffineTransform(translationByX: 10, byY: 10))
        renderer.fillPath(square, paint: .color(Self.red))
        renderer.restoreState()
        renderer.fillPath(square, paint: .color(Self.blue))

        let pixels: PagePixels = Self.pixels(try #require(surface.makeImage()))
        #expect(pixels.matches(Self.red, x: 12, y: 12))
        #expect(pixels.matches(Self.blue, x: 2, y: 2))
        #expect(pixels.isClear(x: 7, y: 7))
    }

    @Test func gradientStaysInsideThePath() throws {
        let surface: any BitmapSurface = try Self.surface()
        let gradient: BrowserGradient = BrowserGradient(
            shape: .linear(start: Point(x: 0, y: 0), end: Point(x: 10, y: 0)),
            stops: [
                BrowserGradient.Stop(offset: 0, color: Self.red),
                BrowserGradient.Stop(offset: 1, color: Self.blue),
            ]
        )
        surface.renderer.fillPath(
            BrowserPath(rect: Rect(left: 0, top: 0, right: 20, bottom: 10)), paint: .gradient(gradient)
        )

        let pixels: PagePixels = Self.pixels(try #require(surface.makeImage()))
        #expect(pixels.matches(Self.red, x: 0, y: 5))
        #expect(pixels.matches(Self.blue, x: 15, y: 5))
        #expect(pixels.isClear(x: 5, y: 15))
    }

    // MARK: - Helpers

    private static func surface(scale: CGFloat = 1) throws -> any BitmapSurface {
        return try #require(
            PlatformServices.backend.makeBitmapSurface(size: Size(width: 20, height: 20), target: RasterTarget(scale: scale))
        )
    }

    private static func pixels(_ image: any BrowserImage) -> PagePixels {
        let page: Rect = Rect(left: 0, top: 0, right: 20, bottom: 20)
        return PagePixels([.image(image: image, rendering: .auto, rect: page, version: 0)], width: 20, height: 20)
    }
}
