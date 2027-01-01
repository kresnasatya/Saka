import Foundation

// MARK: - StorageFiles

struct StorageFiles {
    var folder: URL? = nil
    var unsaved: Set<String> = []

    func file(for origin: String) -> URL? {
        guard let name: String = origin.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return folder?.appendingPathComponent(name + ".json")
    }
}
