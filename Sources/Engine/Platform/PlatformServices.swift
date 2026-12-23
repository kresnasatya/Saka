import Foundation

// MARK: - PlatformServices

enum PlatformServices {
    static let imageDecoder: any ImageDecoder = ImageIODecoder()

    static func makeBitmapSurface(size: CGSize, target: RasterTarget) -> (any BitmapSurface)? {
        return CGBitmapSurface(size: size, target: target)
    }
}
