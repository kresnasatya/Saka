import Foundation
import Testing

@testable import Engine

@Suite struct ImageFileTests {
    private static let svg: Data = Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="4" height="2"/>"#.utf8)

    @Test(arguments: ["image/svg+xml", "IMAGE/SVG+XML; charset=utf-8", " image/svg+xml "])
    func svgContentTypesUseTheSVGDecoder(type: String) throws {
        let image: any BrowserImage = try #require(ImageFile.decode(Self.svg, contentType: type, path: "/logo"))

        #expect(image.width == 4)
        #expect(image.height == 2)
    }

    @Test func theFileNameDecidesOnlyWithoutAContentType() {
        #expect(ImageFile.decode(Self.svg, contentType: nil, path: "/Logo.SVG") != nil)
        #expect(ImageFile.decode(Self.svg, contentType: nil, path: "/logo.png") == nil)
        #expect(ImageFile.decode(Self.svg, contentType: "text/plain", path: "/logo.svg") == nil)
    }

    @Test func aBitmapSentAsSVGIsNotAnImage() {
        let png: Data = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

        #expect(ImageFile.decode(png, contentType: "image/svg+xml", path: "/a.svg") == nil)
    }
}
