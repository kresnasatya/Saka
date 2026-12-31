import Foundation

// MARK: - CanvasBitmap

// HTML §4.12.5: a canvas has one pixel for each unit.
struct CanvasBitmap {
    private let surface: any BitmapSurface

    init?(size: Size) {
        guard let surface: any BitmapSurface = PlatformServices.backend.makeBitmapSurface(size: size, target: RasterTarget(scale: 1)) else { return nil }
        self.surface = surface
    }

    var image: (any BrowserImage)? { surface.makeImage() }

    func draw(_ op: CanvasOp, transform: CanvasTransform) {
        let renderer: any Renderer = surface.renderer
        renderer.saveState()
        renderer.concatenate(transform.matrix)
        op.draw(on: renderer)
        renderer.restoreState()
    }

    func pixels(_ area: PixelArea) -> [UInt32] {
        return surface.readPixels(area).map(PremultipliedPixel.straight)
    }
}
