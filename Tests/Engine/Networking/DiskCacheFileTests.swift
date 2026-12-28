import Foundation
import Testing

@testable import Engine

@Suite struct DiskCacheFileTests {
    private static let start: Date = Date(timeIntervalSince1970: 1_000)

    private func file(body: Data = Data("body".utf8), headers: [String: String] = ["content-type": "text/css"]) throws -> DiskCacheFile {
        let key: CacheKey = try #require(CacheKey(WebURL("https://cdn.example/ä.css?a=1"), by: .embedded(in: Site(WebURL("https://a.example/")))))
        return DiskCacheFile(
            key: key, lifetime: DateInterval(start: Self.start, duration: 600), response: CacheResponse(status: 200, headers: headers, body: body)
        )
    }

    @Test(arguments: [Data(), Data("body".utf8), Data([0, 10, 13, 255, 0]), Data(count: 1_000_000)])
    func everythingComesBackAsItWas(body: Data) throws {
        let file: DiskCacheFile = try file(body: body, headers: ["content-type": "text/css", "x-text": "\"ü\"\n"])

        let read: DiskCacheFile = try #require(DiskCacheFile(data: try file.encoded()))

        #expect(read.key == file.key)
        #expect(read.lifetime == file.lifetime)
        #expect(read.response.status == 200)
        #expect(read.response.headers == file.response.headers)
        #expect(read.response.body == body)
    }

    // MARK: - Damage

    @Test func aFileThatEndsTooEarlyIsRefused() throws {
        let data: Data = try file().encoded()
        for length: Int in 0..<data.count {
            #expect(DiskCacheFile(data: data.prefix(length)) == nil, "\(length) bytes")
        }
        #expect(DiskCacheFile(data: data + Data([0])) == nil)
    }

    @Test func oneChangedByteAnywhereIsEnoughToRefuseAFile() throws {
        let data: Data = try file().encoded()
        for index: Int in data.indices {
            var changed: Data = data
            changed[index] ^= 0xFF
            #expect(DiskCacheFile(data: changed) == nil, "byte \(index)")
        }
    }

    @Test func aFileOfAnotherVersionIsRefused() throws {
        let data: Data = try file().encoded()
        #expect(data.starts(with: DiskCacheFile.signature))
        #expect(DiskCacheFile(data: Data("SakaRC00".utf8) + data.dropFirst(DiskCacheFile.signature.count)) == nil)
    }

    // MARK: - Lifetime

    @Test func anAnswerIsUsedOnlyWithinItsLifetime() throws {
        let file: DiskCacheFile = try file()
        #expect(file.isFresh(at: Self.start))
        #expect(file.isFresh(at: Self.start + 599))
        #expect(!file.isFresh(at: Self.start + 600))
        #expect(!file.isFresh(at: Self.start - 1))
    }
}
