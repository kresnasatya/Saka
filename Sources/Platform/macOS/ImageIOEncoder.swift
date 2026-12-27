import CoreGraphics
import Engine
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - ImageIOEncoder

enum ImageIOEncoder {
    static func encode(_ image: CGImage, as encoding: ImageEncoding) -> Data? {
        let data: NSMutableData = NSMutableData()
        let type: UTType
        var options: [CFString: Any] = [:]
        switch encoding {
        case .png: type = .png
        case .jpeg(let quality):
            type = .jpeg
            options[kCGImageDestinationLossyCompressionQuality] = quality
        }
        guard let destination: CGImageDestination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
