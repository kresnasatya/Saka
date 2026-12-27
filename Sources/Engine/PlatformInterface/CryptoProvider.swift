import Foundation

// MARK: - CryptoProvider

package protocol CryptoProvider: Sendable {
    var curves: any CurveProvider { get }

    func digest(_ data: Data, using hash: CryptoHash) -> Data
    func authenticate(_ message: Data, key: Data, using hash: CryptoHash) -> Data
    func seal(_ message: Data, with key: GCMKey) -> (text: Data, tag: Data)?
    func open(_ text: Data, tag: Data, with key: GCMKey) -> Data?
    func encryptCBC(_ data: Data, key: Data, iv: Data) -> Data?
    func decryptCBC(_ data: Data, key: Data, iv: Data) -> Data?
    func applyCTR(_ data: Data, key: Data, counter: Data) -> Data?
    func derive(_ secret: Data, with derivation: KeyDerivation, count: Int) -> Data?
}

// MARK: - CurveProvider

package protocol CurveProvider: Sendable {
    func newKey(on curve: CurveName) -> Data
    func publicKey(of key: Data, on curve: CurveName) -> Data?
    func read(_ data: Data, as format: CurveKeyFormat, on curve: CurveName) -> Data?
    func write(_ key: Data, as format: CurveKeyFormat, on curve: CurveName) -> Data?
    func sign(_ message: Data, key: CurveKey, using hash: CryptoHash) -> Data?
    func verify(_ signature: Data, of message: Data, key: CurveKey, using hash: CryptoHash) -> Bool
    func agree(_ key: CurveKey, with publicKey: Data) -> Data?
}
