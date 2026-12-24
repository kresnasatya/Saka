import Foundation

// MARK: - CSPHashSource

struct CSPHashSource: Equatable {
    private let algorithm: DigestAlgorithm
    private let digest: String

    // CSP Level 3 §2.3.1, the hash-source grammar: a quoted algorithm name, a dash, and a
    // base64 or base64url value.
    init?(_ text: String) {
        guard text.count > 2, text.hasPrefix("'"), text.hasSuffix("'") else { return nil }
        let parts: [Substring] = text.dropFirst().dropLast().split(separator: "-", maxSplits: 1)
        guard parts.count == 2, let algorithm: DigestAlgorithm = DigestAlgorithm(rawValue: parts[0].lowercased()),
            Self.isBase64Value(parts[1])
        else { return nil }
        self.algorithm = algorithm
        // CSP Level 3 §6.7.3.3: base64url is turned into base64 before comparing.
        self.digest = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    }

    // CSP Level 3 §6.7.3.3: the hash is taken over the UTF-8 bytes of the code.
    func matches(_ code: String) -> Bool {
        return PlatformServices.backend.digest(Data(code.utf8), using: algorithm).base64EncodedString() == digest
    }

    private static func isBase64Value(_ text: Substring) -> Bool {
        let value: Substring = text.prefix(while: { $0 != "=" })
        let padding: Substring = text[value.endIndex...]
        return !value.isEmpty && padding.count <= 2 && padding.allSatisfy({ $0 == "=" })
            && value.allSatisfy({ (c: Character) -> Bool in c.isASCII && (c.isLetter || c.isNumber || "+/-_".contains(c)) })
    }
}
