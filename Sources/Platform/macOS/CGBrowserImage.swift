import Engine
import CoreGraphics

// MARK: - CGBrowserImage

public final class CGBrowserImage: BrowserImage {
    let cgImage: CGImage

    init(_ cgImage: CGImage) {
        self.cgImage = cgImage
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
