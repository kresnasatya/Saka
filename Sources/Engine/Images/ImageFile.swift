import Foundation

// MARK: - ImageFile

enum ImageFile {
    static func decode(_ data: Data, contentType: String?, path: String) -> (any BrowserImage)? {
        guard isSVG(contentType: contentType, path: path) else {
            return PlatformServices.backend.imageDecoder.decode(data)
        }
        return SVGImage(data: data)
    }

    private static func isSVG(contentType: String?, path: String) -> Bool {
        guard let contentType: String else { return path.lowercased().hasSuffix(".svg") }
        let essence: Substring = contentType.prefix(while: { $0 != ";" })
        return essence.trimmingCharacters(in: .whitespaces).lowercased() == "image/svg+xml"
    }
}
