import Foundation

@testable import Engine

// MARK: - Test image

func makeTestImage(width: Int = 1, height: Int = 1) -> any BrowserImage {
    let size: CGSize = CGSize(width: width, height: height)
    guard let surface: any BitmapSurface = PlatformServices.backend.makeBitmapSurface(size: size, target: RasterTarget(scale: 1)),
        let image: any BrowserImage = surface.makeImage()
    else { preconditionFailure("no bitmap of \(width) x \(height)") }
    return image
}
