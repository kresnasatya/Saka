import Foundation

// MARK: - BlobURLEntry

// File API §8.2
struct BlobURLEntry: Sendable {
    let data: Data
    let type: String
    let origin: DocumentOrigin

    var headers: [String: String] {
        let length: [String: String] = ["content-length": String(data.count)]
        return type.isEmpty ? length : length.merging(["content-type": type], uniquingKeysWith: { old, _ in old })
    }
}
