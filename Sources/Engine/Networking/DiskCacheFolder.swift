import Foundation

// MARK: - DiskCacheFolder

struct DiskCacheFolder: Sendable {
    typealias Contents = (index: DiskCacheIndex, strays: [String])

    let address: URL
    private let lock: FolderLock?

    var availableSpace: Int {
        return PlatformServices.backend.availableCacheSpace(at: address.deletingLastPathComponent()) ?? 0
    }

    init(address: URL, lock: FolderLock? = nil) {
        self.address = address
        self.lock = lock
    }

    init?(lockedIn directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let lock: FolderLock = FolderLock(at: directory.appendingPathComponent("Responses.lock")) else { return nil }
        self.init(address: directory.appendingPathComponent("Responses"), lock: lock)
    }

    func read(_ name: String) -> Data? {
        return try? Data(contentsOf: file(name))
    }

    func contains(_ name: String) -> Bool {
        return FileManager.default.fileExists(atPath: file(name).path)
    }

    func write(_ data: Data, to name: String, at now: Date) throws {
        try FileManager.default.createDirectory(at: address, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try data.write(to: file(name), options: .atomic)
        markUsed(name, at: now)
    }

    func remove(_ name: String) throws {
        try remove(at: file(name))
    }

    func removeAll() throws {
        try remove(at: address)
    }

    private func remove(at address: URL) throws {
        do {
            try FileManager.default.removeItem(at: address)
        } catch CocoaError.fileNoSuchFile {}
    }

    func markUsed(_ name: String, at now: Date) {
        try? FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: file(name).path)
    }

    func contents() -> Contents {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let files: [URL] = (try? FileManager.default.contentsOfDirectory(at: address, includingPropertiesForKeys: keys)) ?? []
        var contents: Contents = (DiskCacheIndex(), [])
        for file: URL in files {
            let name: String = file.lastPathComponent
            let values: URLResourceValues? = try? file.resourceValues(forKeys: Set(keys))
            if let size: Int = values?.fileSize, let lastUse: Date = values?.contentModificationDate, let end: Date = DiskCacheFile.uncheckedEnd(of: file) {
                contents.index.insert(DiskCacheIndex.Entry(size: size, end: end, lastUse: lastUse), for: name)
            } else {
                contents.strays.append(name)
            }
        }
        return contents
    }

    private func file(_ name: String) -> URL {
        return address.appendingPathComponent(name)
    }
}
