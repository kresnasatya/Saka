import Engine
import CoreGraphics
import Foundation

// MARK: - CGBrowserImage

public final class CGBrowserImage: BrowserImage {
    let cgImage: CGImage

    init(_ cgImage: CGImage) {
        self.cgImage = cgImage
    }

    convenience init?(pixels: [UInt32], width: Int, height: Int) {
        let data: Data = pixels.map({ $0.littleEndian }).withUnsafeBytes({ Data($0) })
        guard width > 0, height > 0, data.count == width * height * 4, let provider: CGDataProvider = CGDataProvider(data: data as CFData),
            let image: CGImage = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: BrowserColorSpace.sRGB.cgColorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
            )
        else { return nil }
        self.init(image)
    }

    public var width: Int { cgImage.width }
    public var height: Int { cgImage.height }
    public var nativeImage: AnyObject { cgImage }

    public func cropped(to rect: Rect) -> (any BrowserImage)? {
        guard let cropped: CGImage = cgImage.cropping(to: rect.cgRect) else { return nil }
        return CGBrowserImage(cropped)
    }
}

extension BrowserImage {
    public var cgImage: CGImage { (self as! CGBrowserImage).cgImage }
}
