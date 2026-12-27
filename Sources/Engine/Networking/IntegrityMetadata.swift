import Foundation

// MARK: - IntegrityMetadata

// Subresource Integrity §3.3.2 and §3.3.3: only the hashes of the strongest algorithm count.
struct IntegrityMetadata: Sendable {
    private let algorithm: DigestAlgorithm?
    private let digests: [String]

    init(_ text: String) {
        let hashes: [(DigestAlgorithm, String)] = text.split(whereSeparator: { $0.isWhitespace }).compactMap({ (token: Substring) -> (DigestAlgorithm, String)? in
            let parts: [Substring] = token.prefix(while: { $0 != "?" }).split(separator: "-", maxSplits: 1)
            guard parts.count == 2, let algorithm: DigestAlgorithm = DigestAlgorithm(rawValue: parts[0].lowercased()) else { return nil }
            return (algorithm, parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"))
        })
        let strongest: DigestAlgorithm? = DigestAlgorithm.allCases.last(where: { (algorithm: DigestAlgorithm) -> Bool in hashes.contains(where: { $0.0 == algorithm }) })
        self.algorithm = strongest
        self.digests = hashes.filter({ $0.0 == strongest }).map({ $0.1 })
    }

    var isEmpty: Bool { algorithm == nil }

    // Subresource Integrity §3.3.4
    func allows(_ data: Data) -> Bool {
        guard let algorithm: DigestAlgorithm else { return true }
        return digests.contains(PlatformServices.backend.digest(data, using: algorithm).base64EncodedString())
    }
}
