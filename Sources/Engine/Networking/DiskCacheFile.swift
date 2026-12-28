import Foundation

// MARK: - DiskCacheFile

struct DiskCacheFile {
    static let signature: Data = Data("SakaRC01".utf8)

    let key: CacheKey
    let lifetime: DateInterval
    let response: CacheResponse

    func isFresh(at now: Date) -> Bool {
        return lifetime.start <= now && now < lifetime.end
    }
}

// MARK: - Reading and writing

extension DiskCacheFile {
    private struct Head: Codable {
        let key: CacheKey
        let lifetime: DateInterval
        let status: Int
        let headers: [String: String]
    }

    private static let checksumSize: Int = 32
    private static let lengthSize: Int = 4

    init?(data: Data) {
        var rest: Data = data
        guard rest.starts(with: Self.signature) else { return nil }
        rest = rest.dropFirst(Self.signature.count)
        let checksum: Data = rest.prefix(Self.checksumSize)
        rest = rest.dropFirst(Self.checksumSize)
        guard rest.count >= Self.lengthSize, Self.checksum(of: rest) == checksum else { return nil }

        let length: Int = rest.prefix(Self.lengthSize).reduce(0, { $0 << 8 | Int($1) })
        rest = rest.dropFirst(Self.lengthSize)
        guard rest.count >= length, let head: Head = try? JSONDecoder().decode(Head.self, from: rest.prefix(length)) else { return nil }
        self.init(
            key: head.key, lifetime: head.lifetime,
            response: CacheResponse(status: head.status, headers: head.headers, body: Data(rest.dropFirst(length)))
        )
    }

    static func uncheckedEnd(of file: URL) -> Date? {
        guard let handle: FileHandle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        let fixedSize: Int = signature.count + checksumSize + lengthSize
        guard let start: Data = try? handle.read(upToCount: fixedSize), start.count == fixedSize, start.starts(with: signature) else { return nil }
        let length: Int = start.suffix(lengthSize).reduce(0, { $0 << 8 | Int($1) })
        guard let size: UInt64 = try? handle.seekToEnd(), size >= UInt64(fixedSize + length), (try? handle.seek(toOffset: UInt64(fixedSize))) != nil,
            let head: Data = try? handle.read(upToCount: length)
        else { return nil }
        return (try? JSONDecoder().decode(Head.self, from: head))?.lifetime.end
    }

    func encoded() throws -> Data {
        let head: Data = try JSONEncoder().encode(Head(key: key, lifetime: lifetime, status: response.status, headers: response.headers))
        var content: Data = Data(capacity: Self.lengthSize + head.count + response.body.count)
        withUnsafeBytes(of: UInt32(head.count).bigEndian, { content.append(contentsOf: $0) })
        content.append(head)
        content.append(response.body)
        return Self.signature + Self.checksum(of: content) + content
    }

    private static func checksum(of data: Data) -> Data {
        return PlatformServices.backend.digest(data, using: .sha256)
    }
}
