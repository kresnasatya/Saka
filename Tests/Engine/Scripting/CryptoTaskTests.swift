import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct CryptoTaskTests {
    private let vault: CryptoKeyVault = CryptoKeyVault()

    private func answer(_ fields: [String: String]) throws -> [String: String]? {
        return CryptoTask(String(decoding: try JSONEncoder().encode(fields), as: UTF8.self), vault)?.answer()
    }

    // Web Cryptography Level 2 §13.2
    @Test(arguments: [
        ["op": "read", "keyID": "1"], ["op": "writeCurveKey", "keyID": "1", "format": "raw", "curve": "P-256"], ["op": "keep", "dataID": "1"], ["op": "digest", "dataID": "1", "hash": "SHA-1"],
        ["op": "encrypt-CBC", "dataID": "1", "key": "AAAAAAAAAAAAAAAAAAAAAA==", "iv": "AAAAAAAAAAAAAAAAAAAAAA=="], ["op": "encrypt-CBC", "dataID": "1", "key": "AAAAAAAAAAAAAAAAAAAAAA==", "iv": "AAAAAAAAAAAAAAAAAAAAAA==", "keep": "extractable"],
        ["op": "readCurveKey", "dataID": "1", "format": "raw", "curve": "P-256"],
    ])
    func noRequestGetsASecretKeyOut(fields: [String: String]) throws {
        #expect(vault.keep(StoredKey(bytes: Data(1...16), isExtractable: false)) == 1)
        #expect(try answer(fields) == [:])
    }

    @Test func aCopyOfASecretKeyStaysSecret() throws {
        _ = vault.keep(StoredKey(bytes: Data(1...16), isExtractable: false))
        let copy: [String: String]? = try answer(["op": "keep", "dataID": "1", "keep": "extractable"])
        #expect(copy == ["key": "2", "length": "16"])
        #expect(try answer(["op": "read", "keyID": "2"]) == [:])
    }

    @Test func anExtractableKeyCanBeRead() throws {
        _ = vault.keep(StoredKey(bytes: Data([1, 2]), isExtractable: true))
        #expect(try answer(["op": "read", "keyID": "1"]) == ["data": "AQI="])
    }

    @Test(arguments: [("12", "/w=="), ("16", nil), ("0", "")])
    func bitsAreCutOff(bits: String, expected: String?) throws {
        let data: String = Data([255, 255]).prefix(bits == "16" ? 1 : 2).base64EncodedString()
        let found: [String: String]? = try answer(["op": "keep", "data": data, "bits": bits])
        #expect(found?["data"] == (bits == "12" ? "//A=" : expected))
    }

    @Test func aForgottenOrUnknownKeyIsNoKey() throws {
        _ = vault.keep(StoredKey(bytes: Data([1]), isExtractable: true))
        vault.forget(1)
        #expect(try answer(["op": "read", "keyID": "1"]) == nil)
        #expect(try answer(["op": "read", "keyID": "x"]) == nil)
        #expect(vault.count == 0)
    }
}
