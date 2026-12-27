import Foundation

// MARK: - KeyDerivation

package enum KeyDerivation: Sendable {
    // RFC 5869 §2
    case hkdf(CryptoHash, salt: Data, info: Data)
    // RFC 8018 §5.2
    case pbkdf2(CryptoHash, salt: Data, iterations: UInt32)
}
