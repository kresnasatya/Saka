import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

@Suite struct ImageDecodingTests {
    private let decoder: any ImageDecoder = PlatformServices.backend.imageDecoder

    @Test func decodesTheSizeAndColorOfAPNG() throws {
        let image: any BrowserImage = try #require(decoder.decode(Self.redPNG))

        #expect(image.width == 1)
        #expect(image.height == 1)
        let page: Rect = Rect(left: 0, top: 0, right: 10, bottom: 10)
        let pixels: PagePixels = PagePixels(
            [.image(image: image, rendering: .crispEdges, rect: page, version: 0)], width: 10, height: 10
        )
        #expect(pixels.matches(BrowserColor(red: 1, green: 0, blue: 0), x: 5, y: 5))
    }

    @Test(arguments: [Data(), Data("<html>not an image</html>".utf8), redPNG.prefix(8)])
    func rejectsDataWithoutAnImage(data: Data) {
        #expect(decoder.decode(data) == nil)
    }

    @Test func croppingKeepsTheAreaInsideTheImage() throws {
        let image: any BrowserImage = makeTestImage(width: 10, height: 8)

        let inside: any BrowserImage = try #require(image.cropped(to: Rect(left: 2, top: 2, right: 6, bottom: 5)))
        #expect(inside.width == 4)
        #expect(inside.height == 3)
        let overhanging: any BrowserImage = try #require(image.cropped(to: Rect(left: 6, top: 6, right: 16, bottom: 16)))
        #expect(overhanging.width == 4)
        #expect(overhanging.height == 2)
        #expect(image.cropped(to: Rect(left: 50, top: 50, right: 54, bottom: 54)) == nil)
    }

    private static let redPNG: Data = Data(
        base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC"
    )!
}
