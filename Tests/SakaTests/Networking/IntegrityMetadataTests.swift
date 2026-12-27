import Foundation
import Testing

@testable import Engine

struct IntegrityMetadataTests {
    private static let good256: String = "sha256-LPJNul+wow4m6DsqxbninhsWHlwfp0JecwQzYpOLmCQ="

    // Subresource Integrity §3.3.4
    @Test(arguments: [
        ("", true), ("nonsense", true), ("md5-abc", true), (good256, true), (" \(good256)?ct=a/b  ", true), ("sha256-AAAA", false), ("sha256-AAAA \(good256)", true), ("sha512-AAAA \(good256)", false), ("SHA256-AAAA", false),
    ])
    func onlyTheStrongestHashesCount(metadata: String, isAllowed: Bool) {
        #expect(IntegrityMetadata(metadata).allows(Data("hello".utf8)) == isAllowed)
    }
}
