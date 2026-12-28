import Foundation

// MARK: - CryptoTask

// Web Cryptography Level 2 §14.3: the part of an operation that runs beside the page. No result stands for a failure.
struct CryptoTask: Sendable {
    private let fields: [String: String]
    private let keys: [String: StoredKey]
    private let vault: CryptoKeyVault

    init?(_ text: String, _ vault: CryptoKeyVault) {
        guard let fields: [String: String] = try? JSONDecoder().decode([String: String].self, from: Data(text.utf8)) else { return nil }
        var keys: [String: StoredKey] = [:]
        for name: String in ["key", "publicKey", "data"] {
            guard let id: String = fields[name + "ID"] else { continue }
            guard let key: StoredKey = Int(id).flatMap({ vault.key($0) }) else { return nil }
            keys[name] = key
        }
        self.fields = fields
        self.keys = keys
        self.vault = vault
    }

    private var provider: any CryptoProvider { PlatformServices.backend.crypto }

    // MARK: - Answer

    // Web Cryptography Level 2 §13.2 "[[extractable]]": the bytes of such a key never reach a script.
    func answer() -> [String: String] {
        guard isAllowed, let result: Data = run().flatMap({ cut($0) }) else { return [:] }
        guard let wish: String = fields["keep"] else { return ["data": result.base64EncodedString()] }
        let isExtractable: Bool = wish == "extractable" && keys["data"]?.isExtractable != false
        if fields["shape"] == "jwk" { return webKey(result, isExtractable: isExtractable) }
        return kept(result, isExtractable: isExtractable)
    }

    private var isAllowed: Bool {
        let operation: String? = fields["op"]
        if operation == "read" || operation == "writeCurveKey" { return keys["key"]?.isExtractable == true }
        return keys["data"] == nil || (fields["keep"] != nil && (operation == "keep" || operation == "readCurveKey"))
    }

    private func kept(_ bytes: Data, isExtractable: Bool) -> [String: String] {
        return ["key": String(vault.keep(StoredKey(bytes: bytes, isExtractable: isExtractable))), "length": String(bytes.count)]
    }

    private func cut(_ bytes: Data) -> Data? {
        guard let bits: Int = fields["bits"].flatMap({ Int($0) }) else { return bytes }
        guard bits <= bytes.count * 8 else { return nil }
        var result: Data = Data(bytes.prefix((bits + 7) / 8))
        if bits % 8 != 0 { result[result.count - 1] &= UInt8(truncatingIfNeeded: 255 << (8 - bits % 8)) }
        return result
    }

    // RFC 7518 §6.2.2 and §6.4: "d" and "k" are the secret members.
    private func webKey(_ text: Data, isExtractable: Bool) -> [String: String] {
        guard var members: [String: Any] = (try? JSONSerialization.jsonObject(with: text)) as? [String: Any] else { return ["jwk": "null"] }
        var answer: [String: String] = [:]
        for name: String in ["d", "k"] where members[name] != nil {
            guard answer.isEmpty, let bytes: Data = (members[name] as? String).flatMap({ Data(base64URL: $0) }) else {
                members[name] = false
                continue
            }
            members[name] = nil
            answer = kept(bytes, isExtractable: isExtractable)
        }
        answer["jwk"] = (try? JSONSerialization.data(withJSONObject: members)).map({ String(decoding: $0, as: UTF8.self) }) ?? "null"
        return answer
    }

    // MARK: - Operations

    private func run() -> Data? {
        switch fields["op"] {
        case "keep": return bytes("data")
        case "read": return bytes("key")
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
        if let key: StoredKey = keys[name] { return key.bytes }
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

// MARK: - Data

private extension Data {
    // RFC 4648 §5
    init?(base64URL text: String) {
        guard text.utf8.count % 4 != 1, text.utf8.allSatisfy({ (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0 | 0x20) || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) || $0 == UInt8(ascii: "-") || $0 == UInt8(ascii: "_") }) else { return nil }
        let plain: String = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        self.init(base64Encoded: plain + String(repeating: "=", count: (4 - plain.utf8.count % 4) % 4))
    }
}
