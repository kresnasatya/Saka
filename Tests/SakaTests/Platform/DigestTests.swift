import Foundation
import Testing

@testable import Engine

@Suite struct DigestTests {
    @Test(arguments: [
        (DigestAlgorithm.sha256, "", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        (.sha256, "abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        (.sha384, "abc", "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7"),
        (.sha512, "abc", """
            ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a\
            2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f
            """),
    ])
    func matchesThePublishedValues(algorithm: DigestAlgorithm, text: String, expected: String) {
        let digest: Data = PlatformServices.backend.digest(Data(text.utf8), using: algorithm)
        #expect(digest.map({ String(format: "%02x", $0) }).joined() == expected)
    }
}
