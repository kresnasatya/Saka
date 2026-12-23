import Foundation

// MARK: - BitmapRenderer

public enum BitmapRenderer {
    public static func render(
        size: CGSize,
        target: RasterTarget,
        backgroundColor: BrowserColor? = nil,
        _ draw: (any Renderer) -> Void
    ) -> (any BrowserImage)? {
        guard let surface: any BitmapSurface = PlatformServices.backend.makeBitmapSurface(size: size, target: target) else {
            return nil
        }
        if let backgroundColor: BrowserColor {
            surface.renderer.fillRect(
                Rect(left: 0, top: 0, right: size.width, bottom: size.height), color: backgroundColor
            )
        }
        draw(surface.renderer)
        return surface.makeImage()
    }
}
