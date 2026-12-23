import Foundation

enum EngineResources {
    private final class BundleToken {}

    private static let folderNames: [String] = ["Saka_Engine.bundle", "Saka_Engine.resources"]

    static let bundle: Bundle = {
        var directories: [URL] = []
        if let resourceURL: URL = Bundle.main.resourceURL {
            directories.append(resourceURL)
        }
        var directory: URL = Bundle(for: BundleToken.self).bundleURL
        for _ in 0..<4 {
            directories.append(directory)
            directory = directory.deletingLastPathComponent()
        }
        directories.append(Bundle.main.bundleURL)
        guard let bundle: Bundle = locate(in: directories) else {
            fatalError("could not find any of \(folderNames)")
        }
        return bundle
    }()

    static func locate(in directories: [URL]) -> Bundle? {
        for directory in directories {
            for name in folderNames {
                if let bundle: Bundle = Bundle(url: directory.appendingPathComponent(name)) {
                    return bundle
                }
            }
        }
        return nil
    }
}
