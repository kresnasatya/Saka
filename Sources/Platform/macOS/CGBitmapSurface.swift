import Engine
import CoreGraphics

// MARK: - CGBitmapSurface

final class CGBitmapSurface: BitmapSurface {
    private let context: CGContext
    let renderer: any Renderer

    init?(size: CGSize, target: RasterTarget) {
        let pixelWidth: Int = Int((size.width * target.scale).rounded())
        let pixelHeight: Int = Int((size.height * target.scale).rounded())
        guard pixelWidth > 0, pixelHeight > 0,
            let context: CGContext = CGContext(
                data: nil,
                width: pixelWidth,
                height: pixelHeight,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: target.colorSpace.cgColorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }

        context.scaleBy(x: target.scale, y: target.scale)
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        self.context = context
        self.renderer = CGRenderer(cg: context, canvasSize: size, target: target)
    }

    func makeImage() -> (any BrowserImage)? {
        guard let image: CGImage = context.makeImage() else { return nil }
        return CGBrowserImage(image)
    }
}
