import Foundation

// MARK: - ImageFile

enum ImageFile {
    static func decode(_ data: Data, contentType: String?, path: String) -> (any BrowserImage)? {
        guard isSVG(contentType: contentType, path: path) else {
            return PlatformServices.backend.imageDecoder.decode(data)
        }
        return SVGImage(data: data)
    }

    // HTML §4.12.5.5: an image type without alpha is drawn on black.
    static func encode(_ image: any BrowserImage, as encoding: ImageEncoding) -> Data? {
        guard case .jpeg = encoding else { return PlatformServices.backend.encode(image, as: encoding) }
        let size: Size = Size(width: CGFloat(image.width), height: CGFloat(image.height))
        guard let surface: any BitmapSurface = PlatformServices.backend.makeBitmapSurface(size: size, target: RasterTarget(scale: 1)) else { return nil }
        let area: Rect = Rect(left: 0, top: 0, right: size.width, bottom: size.height)
        surface.renderer.fillRect(area, color: BrowserColor(red: 0, green: 0, blue: 0))
        image.draw(on: surface.renderer, in: area, rendering: .auto)
        return surface.makeImage().flatMap({ PlatformServices.backend.encode($0, as: encoding) })
    }

    private static func isSVG(contentType: String?, path: String) -> Bool {
        guard let contentType: String else { return path.lowercased().hasSuffix(".svg") }
        let essence: Substring = contentType.prefix(while: { $0 != ";" })
        return essence.trimmingCharacters(in: .whitespaces).lowercased() == "image/svg+xml"
    }
}
