import Engine
import Foundation
import ImageIO

// MARK: - ImageIODecoder

struct ImageIODecoder: ImageDecoder {
    func decode(_ data: Data) -> (any BrowserImage)? {
        guard let source: CGImageSource = CGImageSourceCreateWithData(data as CFData, nil),
            let image: CGImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return CGBrowserImage(image)
    }
}
