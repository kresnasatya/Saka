// MARK: - CryptoHash

// Web Cryptography Level 2 §32.2
package enum CryptoHash: String, Sendable {
    case sha1 = "SHA-1"
    case sha256 = "SHA-256"
    case sha384 = "SHA-384"
    case sha512 = "SHA-512"
}
