import CommonCrypto
import CryptoKit
import Engine
import Foundation

// MARK: - CryptoKitProvider

struct CryptoKitProvider: CryptoProvider {
    let curves: any CurveProvider = CryptoKitCurves()

    func digest(_ data: Data, using hash: CryptoHash) -> Data {
        return Data(hash.function.hash(data: data))
    }

    func authenticate(_ message: Data, key: Data, using hash: CryptoHash) -> Data {
        func code<H: HashFunction>(_: H.Type) -> Data {
            return Data(HMAC<H>.authenticationCode(for: message, using: SymmetricKey(data: key)))
        }
        return code(hash.function)
    }

    func seal(_ message: Data, with key: GCMKey) -> (text: Data, tag: Data)? {
        guard let nonce: AES.GCM.Nonce = try? AES.GCM.Nonce(data: key.iv),
            let box: AES.GCM.SealedBox = try? AES.GCM.seal(message, using: SymmetricKey(data: key.key), nonce: nonce, authenticating: key.additionalData)
        else { return nil }
        return (box.ciphertext, box.tag)
    }

    func open(_ text: Data, tag: Data, with key: GCMKey) -> Data? {
        guard let nonce: AES.GCM.Nonce = try? AES.GCM.Nonce(data: key.iv), let box: AES.GCM.SealedBox = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: text, tag: tag)
        else { return nil }
        return try? AES.GCM.open(box, using: SymmetricKey(data: key.key), authenticating: key.additionalData)
    }

    func encryptCBC(_ data: Data, key: Data, iv: Data) -> Data? {
        return CommonCipher(operation: CCOperation(kCCEncrypt), mode: CCMode(kCCModeCBC), padding: CCPadding(ccPKCS7Padding)).run(data, key: key, iv: iv)
    }

    func decryptCBC(_ data: Data, key: Data, iv: Data) -> Data? {
        return CommonCipher(operation: CCOperation(kCCDecrypt), mode: CCMode(kCCModeCBC), padding: CCPadding(ccNoPadding)).run(data, key: key, iv: iv)
    }

    func applyCTR(_ data: Data, key: Data, counter: Data) -> Data? {
        return CommonCipher(operation: CCOperation(kCCEncrypt), mode: CCMode(kCCModeCTR), padding: CCPadding(ccNoPadding)).run(data, key: key, iv: counter)
    }

    func derive(_ secret: Data, with derivation: KeyDerivation, count: Int) -> Data? {
        switch derivation {
        case .hkdf(let hash, let salt, let info):
            func bytes<H: HashFunction>(_: H.Type) -> Data {
                return HKDF<H>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), salt: salt, info: info, outputByteCount: count).withUnsafeBytes({ Data($0) })
            }
            return bytes(hash.function)
        case .pbkdf2(let hash, let salt, let iterations):
            var derived: [UInt8] = [UInt8](repeating: 0, count: count)
            let password: [CChar] = secret.map({ CChar(bitPattern: $0) }) + [0]
            let status: Int32 = CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2), password, secret.count, [UInt8](salt) + [0], salt.count, hash.pseudoRandomFunction, iterations, &derived, count
            )
            return status == Int32(kCCSuccess) ? Data(derived) : nil
        }
    }
}

// MARK: - CommonCipher

private struct CommonCipher {
    let operation: CCOperation
    let mode: CCMode
    let padding: CCPadding

    func run(_ data: Data, key: Data, iv: Data) -> Data? {
        var created: CCCryptorRef?
        let options: CCModeOptions = mode == CCMode(kCCModeCTR) ? CCModeOptions(kCCModeOptionCTR_BE) : 0
        guard CCCryptorCreateWithMode(operation, mode, CCAlgorithm(kCCAlgorithmAES), padding, [UInt8](iv), [UInt8](key), key.count, nil, 0, 0, options, &created) == kCCSuccess,
            let cryptor: CCCryptorRef = created
        else { return nil }
        defer { CCCryptorRelease(cryptor) }
        var output: [UInt8] = [UInt8](repeating: 0, count: CCCryptorGetOutputLength(cryptor, data.count, true))
        let capacity: Int = output.count
        var updated: Int = 0
        var finished: Int = 0
        guard CCCryptorUpdate(cryptor, [UInt8](data), data.count, &output, capacity, &updated) == kCCSuccess else { return nil }
        let status: CCCryptorStatus = output.withUnsafeMutableBytes({ (bytes: UnsafeMutableRawBufferPointer) -> CCCryptorStatus in
            CCCryptorFinal(cryptor, bytes.baseAddress.map({ $0 + updated }), capacity - updated, &finished)
        })
        return status == kCCSuccess ? Data(output.prefix(updated + finished)) : nil
    }
}

// MARK: - Hash functions

extension CryptoHash {
    var function: any HashFunction.Type {
        switch self {
        case .sha1: return Insecure.SHA1.self
        case .sha256: return SHA256.self
        case .sha384: return SHA384.self
        case .sha512: return SHA512.self
        }
    }

    fileprivate var pseudoRandomFunction: CCPseudoRandomAlgorithm {
        switch self {
        case .sha1: return CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1)
        case .sha256: return CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256)
        case .sha384: return CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA384)
        case .sha512: return CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512)
        }
    }
}
