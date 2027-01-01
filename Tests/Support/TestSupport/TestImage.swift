import Foundation

@testable import Engine

// MARK: - Test image

func makeTestImage(width: Int = 1, height: Int = 1) -> any BrowserImage {
    let pixels: [UInt32] = [UInt32](repeating: 0, count: width * height)
    guard let image: any BrowserImage = PlatformServices.backend.makeImage(pixels: pixels, width: width, height: height) else { preconditionFailure("no image of \(width) x \(height)") }
    return image
}
