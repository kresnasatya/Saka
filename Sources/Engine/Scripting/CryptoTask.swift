import Foundation

// MARK: - CryptoTask

// Web Cryptography Level 2 §14.3: the part of an operation that runs beside the page. No result stands for a failure.
struct CryptoTask: Sendable {
    private let fields: [String: String]

    init?(_ text: String) {
        guard let fields: [String: String] = try? JSONDecoder().decode([String: String].self, from: Data(text.utf8)) else { return nil }
        self.fields = fields
    }

    private var provider: any CryptoProvider { PlatformServices.backend.crypto }

    func run() -> Data? {
        switch fields["op"] {
        case "random": return randomBytes(whole("length"))
        case "digest": return hash.map({ provider.digest(bytes("data"), using: $0) })
        case "sign-HMAC": return hash.map({ provider.authenticate(bytes("data"), key: bytes("key"), using: $0) })
        case "verify-HMAC": return hash.map({ answer(isSame(provider.authenticate(bytes("data"), key: bytes("key"), using: $0), bytes("signature"))) })
        case "encrypt-GCM": return sealGCM()
        case "decrypt-GCM": return openGCM()
        case "encrypt-CBC": return provider.encryptCBC(bytes("data"), key: bytes("key"), iv: bytes("iv"))
        case "decrypt-CBC": return openCBC()
        case "encrypt-CTR", "decrypt-CTR": return CounterMode(key: bytes("key"), counter: bytes("iv"), bits: whole("counterBits")).run(bytes("data"), with: provider)
        case "HKDF": return hash.flatMap({ provider.derive(bytes("key"), with: .hkdf($0, salt: bytes("salt"), info: bytes("info")), count: whole("length")) })
        case "PBKDF2":
            guard let hash: CryptoHash, let iterations: UInt32 = UInt32(exactly: whole("iterations")) else { return nil }
            return provider.derive(bytes("key"), with: .pbkdf2(hash, salt: bytes("salt"), iterations: iterations), count: whole("length"))
        default: return runCurve()
        }
    }

    private func runCurve() -> Data? {
        guard let curve: CurveName = fields["curve"].flatMap({ CurveName(rawValue: $0) }) else { return nil }
        let curves: any CurveProvider = provider.curves
        let key: CurveKey = CurveKey(bytes: bytes("key"), curve: curve)
        let format: CurveKeyFormat? = fields["format"].flatMap({ CurveKeyFormat(rawValue: $0) })
        switch fields["op"] {
        case "newCurveKey": return curves.newKey(on: curve)
        case "publicKey": return curves.publicKey(of: key.bytes, on: curve)
        case "readCurveKey": return format.flatMap({ curves.read(bytes("data"), as: $0, on: curve) })
        case "writeCurveKey": return format.flatMap({ curves.write(key.bytes, as: $0, on: curve) })
        case "sign-ECDSA": return hash.flatMap({ curves.sign(bytes("data"), key: key, using: $0) })
        case "verify-ECDSA": return hash.map({ answer(curves.verify(bytes("signature"), of: bytes("data"), key: key, using: $0)) })
        case "agree": return curves.agree(key, with: bytes("publicKey"))
        default: return nil
        }
    }

    // MARK: - AES

    private var gcmKey: GCMKey { GCMKey(key: bytes("key"), iv: bytes("iv"), additionalData: bytes("additionalData")) }

    private func sealGCM() -> Data? {
        return provider.seal(bytes("data"), with: gcmKey).map({ $0.text + $0.tag.prefix(whole("tagBytes")) })
    }

    // Web Cryptography Level 2 §29.4.2: the platform reads only whole tags. Saka takes a shorter one apart
    // with the counter of NIST SP 800-38D §7.2 and compares it with the tag of the same text.
    private func openGCM() -> Data? {
        let data: Data = bytes("data")
        let count: Int = whole("tagBytes")
        guard data.count >= count else { return nil }
        let text: Data = Data(data.dropLast(count))
        let tag: Data = Data(data.suffix(count))
        guard count < 16 else { return provider.open(text, tag: tag, with: gcmKey) }
        guard gcmKey.iv.count == 12, let plain: Data = provider.applyCTR(text, key: gcmKey.key, counter: gcmKey.iv + [0, 0, 0, 2]),
            let sealed: (text: Data, tag: Data) = provider.seal(plain, with: gcmKey), isSame(sealed.tag.prefix(count), tag)
        else { return nil }
        return plain
    }

    // Web Cryptography Level 2 §28.4.2: every byte of the padding is checked.
    private func openCBC() -> Data? {
        let data: Data = bytes("data")
        guard !data.isEmpty, data.count % 16 == 0, let padded: Data = provider.decryptCBC(data, key: bytes("key"), iv: bytes("iv")), let last: UInt8 = padded.last,
            (1...16).contains(last), padded.suffix(Int(last)).allSatisfy({ $0 == last })
        else { return nil }
        return Data(padded.dropLast(Int(last)))
    }

    // MARK: - Fields

    private var hash: CryptoHash? { fields["hash"].flatMap({ CryptoHash(rawValue: $0) }) }

    private func bytes(_ name: String) -> Data {
        return fields[name].flatMap({ Data(base64Encoded: $0) }) ?? Data()
    }

    private func whole(_ name: String) -> Int {
        return fields[name].flatMap({ Int($0) }) ?? 0
    }

    private func answer(_ isTrue: Bool) -> Data {
        return Data([isTrue ? 1 : 0])
    }

    private func isSame(_ one: Data, _ other: Data) -> Bool {
        return one.count == other.count && zip(one, other).reduce(UInt8(0), { $0 | ($1.0 ^ $1.1) }) == 0
    }

    private func randomBytes(_ count: Int) -> Data {
        var generator: SystemRandomNumberGenerator = SystemRandomNumberGenerator()
        return Data((0..<count).map({ (_: Int) -> UInt8 in UInt8.random(in: 0...255, using: &generator) }))
    }
}
