import Foundation

enum BrokenImage {
    static let image: any BrowserImage = {
        guard let url: URL = EngineResources.bundle.url(forResource: "Broken_Image", withExtension: "png"),
            let data: Data = try? Data(contentsOf: url),
            let image: any BrowserImage = PlatformServices.backend.imageDecoder.decode(data)
        else {
            fatalError("Broken_Image.png missing from bundle")
        }
        return image
    }()

    static func replacement(for attributes: [String: String]) -> (any BrowserImage)? {
        hasAltText(attributes) ? image : nil
    }

    static func hasAltText(_ attributes: [String: String]) -> Bool {
        guard let alt: String = attributes["alt"] else { return false }
        return !alt.isEmpty
    }
}
