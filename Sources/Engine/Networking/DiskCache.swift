import Foundation

// MARK: - DiskCache

actor DiskCache {
    private let folder: URL
    private var isWorking: Bool = true

    init(folder: URL) {
        self.folder = folder
    }

    func get(_ key: CacheKey, now: Date = Date()) -> DiskCacheFile? {
        let address: URL = address(of: key)
        guard isWorking, let data: Data = try? Data(contentsOf: address) else { return nil }
        guard let file: DiskCacheFile = DiskCacheFile(data: data), file.key == key, file.isFresh(at: now) else {
            remove(address)
            return nil
        }
        return file
    }

    func update(_ key: CacheKey, with response: CacheResponse, until end: Date?, now: Date = Date()) {
        guard isWorking else { return }
        let address: URL = address(of: key)
        guard let end: Date, end > now else { return remove(address) }
        do {
            let data: Data = try DiskCacheFile(key: key, lifetime: DateInterval(start: now, end: end), response: response).encoded()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: address, options: .atomic)
        } catch {
            remove(address)
            turnOff(because: error)
        }
    }

    // MARK: - Files

    private func address(of key: CacheKey) -> URL {
        let text: String = "\(key.status.rawValue)\n\(key.partition.scheme)\n\(key.partition.domain)\n\(key.address)"
        let digest: Data = PlatformServices.backend.digest(Data(text.utf8), using: .sha256)
        return folder.appendingPathComponent(digest.map({ String(format: "%02x", $0) }).joined())
    }

    private func remove(_ address: URL) {
        do {
            try FileManager.default.removeItem(at: address)
        } catch CocoaError.fileNoSuchFile {
        } catch {
            turnOff(because: error)
        }
    }

    private func turnOff(because error: any Error) {
        guard isWorking else { return }
        isWorking = false
        print("The disk cache is off until the next start:", error.localizedDescription)
    }
}
