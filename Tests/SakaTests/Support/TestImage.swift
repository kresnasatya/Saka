import CoreGraphics

@testable import Engine

// MARK: - Test image

func makeTestImage(width: Int = 1, height: Int = 1) -> any BrowserImage {
    let context: CGContext = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: BrowserColorSpace.sRGB.cgColorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    return CGBrowserImage(context.makeImage()!)
}
