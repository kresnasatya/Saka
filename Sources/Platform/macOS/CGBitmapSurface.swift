import Engine
import CoreGraphics

// MARK: - CGBitmapSurface

final class CGBitmapSurface: BitmapSurface {
    private let context: CGContext
    let renderer: any Renderer

    init?(size: Size, target: RasterTarget) {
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

    func readPixels(_ area: PixelArea) -> [UInt32] {
        var pixels: [UInt32] = Array(repeating: 0, count: area.count)
        let columns: Range<Int> = max(area.left, 0)..<max(max(area.left, 0), min(area.left + area.width, context.width))
        guard let data: UnsafeMutableRawPointer = context.data, !columns.isEmpty else { return pixels }
        for row: Int in 0..<area.height where (0..<context.height).contains(area.top + row) {
            let line: UnsafeMutableRawPointer = data + (area.top + row) * context.bytesPerRow
            for column: Int in columns {
                pixels[row * area.width + column - area.left] = UInt32(littleEndian: line.load(fromByteOffset: column * 4, as: UInt32.self))
            }
        }
        return pixels
    }
}
