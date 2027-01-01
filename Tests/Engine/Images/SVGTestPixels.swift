import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

// MARK: - SVGTestPixels

enum SVGTestPixels {
    static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    static let blue: BrowserColor = BrowserColor(red: 0, green: 0, blue: 1)
    static let green: BrowserColor = BrowserColor(red: 0, green: 1, blue: 0)
    static let black: BrowserColor = BrowserColor(red: 0, green: 0, blue: 0)

    static func draw(_ content: String, attributes: String = #"viewBox="0 0 40 40""#) throws -> PagePixels {
        let source: String = "<svg xmlns=\"http://www.w3.org/2000/svg\" \(attributes)>\(content)</svg>"
        let image: SVGImage = try #require(SVGImage(data: Data(source.utf8)))
        let page: Rect = Rect(left: 0, top: 0, right: 40, bottom: 40)
        return PagePixels([.image(image: image, rendering: .auto, rect: page, version: 0)], width: 40, height: 40)
    }
}
