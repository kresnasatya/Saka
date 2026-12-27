import CryptoKit
import Engine
import Foundation

// MARK: - CryptoKitCurves

struct CryptoKitCurves: CurveProvider {
    func newKey(on curve: CurveName) -> Data {
        return curve.signing.newKey()
    }

    func publicKey(of key: Data, on curve: CurveName) -> Data? {
        return curve.signing.publicKey(of: key)
    }

    func read(_ data: Data, as format: CurveKeyFormat, on curve: CurveName) -> Data? {
        return curve.signing.read(data, as: format)
    }

    func write(_ key: Data, as format: CurveKeyFormat, on curve: CurveName) -> Data? {
        return curve.signing.write(key, as: format)
    }

    func sign(_ message: Data, key: CurveKey, using hash: CryptoHash) -> Data? {
        func made<H: HashFunction>(_: H.Type) -> Data? {
            return key.curve.signing.sign(H.hash(data: message), key: key.bytes)
        }
        return made(hash.function)
    }

    func verify(_ signature: Data, of message: Data, key: CurveKey, using hash: CryptoHash) -> Bool {
        func fits<H: HashFunction>(_: H.Type) -> Bool {
            return key.curve.signing.verify(signature, of: H.hash(data: message), key: key.bytes)
        }
        return fits(hash.function)
    }

    func agree(_ key: CurveKey, with publicKey: Data) -> Data? {
        return key.curve.agreement.agree(key.bytes, with: publicKey)
    }
}

private extension CurveName {
    var signing: any SigningKey.Type {
        switch self {
        case .p256: return P256.Signing.PrivateKey.self
        case .p384: return P384.Signing.PrivateKey.self
        case .p521: return P521.Signing.PrivateKey.self
        }
    }

    var agreement: any AgreementKey.Type {
        switch self {
        case .p256: return P256.KeyAgreement.PrivateKey.self
        case .p384: return P384.KeyAgreement.PrivateKey.self
        case .p521: return P521.KeyAgreement.PrivateKey.self
        }
    }
}

// MARK: - SigningKey

private protocol SigningPublicKey {
    associatedtype Signature: SignatureBytes

    init<Bytes: ContiguousBytes>(x963Representation: Bytes) throws
    init<Bytes: RandomAccessCollection>(derRepresentation: Bytes) throws where Bytes.Element == UInt8
    var x963Representation: Data { get }
    var derRepresentation: Data { get }
    func isValidSignature<D: Digest>(_ signature: Signature, for digest: D) -> Bool
}

private protocol SignatureBytes {
    init<Bytes: DataProtocol>(rawRepresentation: Bytes) throws
    var rawRepresentation: Data { get }
}

private protocol SigningKey {
    associatedtype PublicKey: SigningPublicKey

    init(compactRepresentable: Bool)
    init<Bytes: ContiguousBytes>(rawRepresentation: Bytes) throws
    init<Bytes: RandomAccessCollection>(derRepresentation: Bytes) throws where Bytes.Element == UInt8
    var rawRepresentation: Data { get }
    var derRepresentation: Data { get }
    var publicKey: PublicKey { get }
    func signature<D: Digest>(for digest: D) throws -> PublicKey.Signature
}

private extension SigningKey {
    static func newKey() -> Data {
        return Self(compactRepresentable: false).rawRepresentation
    }

    static func publicKey(of key: Data) -> Data? {
        return try? Self(rawRepresentation: key).publicKey.x963Representation
    }

    static func read(_ data: Data, as format: CurveKeyFormat) -> Data? {
        switch format {
        case .raw: return try? PublicKey(x963Representation: data).x963Representation
        case .spki: return try? PublicKey(derRepresentation: data).x963Representation
        case .pkcs8: return try? Self(derRepresentation: data).rawRepresentation
        }
    }

    static func write(_ key: Data, as format: CurveKeyFormat) -> Data? {
        switch format {
        case .raw: return key
        case .spki: return try? PublicKey(x963Representation: key).derRepresentation
        case .pkcs8: return try? Self(rawRepresentation: key).derRepresentation
        }
    }

    static func sign(_ digest: some Digest, key: Data) -> Data? {
        return try? Self(rawRepresentation: key).signature(for: digest).rawRepresentation
    }

    static func verify(_ signature: Data, of digest: some Digest, key: Data) -> Bool {
        guard let signature: PublicKey.Signature = try? PublicKey.Signature(rawRepresentation: signature), let key: PublicKey = try? PublicKey(x963Representation: key) else { return false }
        return key.isValidSignature(signature, for: digest)
    }
}

extension P256.Signing.ECDSASignature: SignatureBytes {}
extension P384.Signing.ECDSASignature: SignatureBytes {}
extension P521.Signing.ECDSASignature: SignatureBytes {}
extension P256.Signing.PublicKey: SigningPublicKey {}
extension P384.Signing.PublicKey: SigningPublicKey {}
extension P521.Signing.PublicKey: SigningPublicKey {}
extension P256.Signing.PrivateKey: SigningKey {}
extension P384.Signing.PrivateKey: SigningKey {}
extension P521.Signing.PrivateKey: SigningKey {}

// MARK: - AgreementKey

private protocol AgreementPublicKey {
    init<Bytes: ContiguousBytes>(x963Representation: Bytes) throws
}

private protocol AgreementKey {
    associatedtype PublicKey: AgreementPublicKey

    init<Bytes: ContiguousBytes>(rawRepresentation: Bytes) throws
    func sharedSecretFromKeyAgreement(with publicKeyShare: PublicKey) throws -> SharedSecret
}

private extension AgreementKey {
    static func agree(_ key: Data, with publicKey: Data) -> Data? {
        guard let own: Self = try? Self(rawRepresentation: key), let other: PublicKey = try? PublicKey(x963Representation: publicKey) else { return nil }
        return try? own.sharedSecretFromKeyAgreement(with: other).withUnsafeBytes({ Data($0) })
    }
}

extension P256.KeyAgreement.PublicKey: AgreementPublicKey {}
extension P384.KeyAgreement.PublicKey: AgreementPublicKey {}
extension P521.KeyAgreement.PublicKey: AgreementPublicKey {}
extension P256.KeyAgreement.PrivateKey: AgreementKey {}
extension P384.KeyAgreement.PrivateKey: AgreementKey {}
extension P521.KeyAgreement.PrivateKey: AgreementKey {}
