import Foundation

// MARK: - DiskCache

actor DiskCache {
    private let folder: DiskCacheFolder
    private var budget: CacheBudget
    private var index: DiskCacheIndex = DiskCacheIndex()
    private var isWorking: Bool = true

    var size: Int { index.size }

    init(folder: DiskCacheFolder, budget: CacheBudget) {
        self.folder = folder
        self.budget = budget
    }

    func get(_ key: CacheKey, now: Date = Date()) -> DiskCacheFile? {
        guard isWorking else { return nil }
        let name: String = Self.name(of: key)
        guard let data: Data = folder.read(name), let file: DiskCacheFile = DiskCacheFile(data: data), file.key == key, file.isFresh(at: now) else {
            remove(name)
            return nil
        }
        index.use(name, at: now)
        folder.markUsed(name, at: now)
        return file
    }

    func update(_ key: CacheKey, with response: CacheResponse, until end: Date?, now: Date = Date()) {
        guard isWorking else { return }
        let name: String = Self.name(of: key)
        guard let end: Date, end > now, response.size <= budget.largestAnswer else { return remove(name) }
        do {
            let data: Data = try DiskCacheFile(key: key, lifetime: DateInterval(start: now, end: end), response: response).encoded()
            try folder.write(data, to: name, at: now)
            index.insert(DiskCacheIndex.Entry(size: data.count, end: end, lastUse: now), for: name)
        } catch {
            remove(name)
            turnOff(because: error)
        }
        if index.size > budget.total { evict(downTo: budget.afterEviction, now: now) }
    }

    func empty() -> Bool {
        index = DiskCacheIndex()
        do {
            try folder.removeAll()
            isWorking = true
        } catch {
            turnOff(because: error)
        }
        return isWorking
    }

    // MARK: - Making room

    func readFolder(now: Date = Date()) async {
        let folder: DiskCacheFolder = folder
        let contents: DiskCacheFolder.Contents = await Task.detached(priority: .utility, operation: { folder.contents() }).value
        for name: String in contents.strays where !index.contains(name) { remove(name) }
        index.addMissing(from: contents.index, where: { folder.contains($0) })
        evict(downTo: index.size > budget.total ? budget.afterEviction : budget.total, now: now)
    }

    func limit(to budget: CacheBudget, now: Date = Date()) {
        self.budget = budget
        if index.size > budget.total { evict(downTo: budget.total, now: now) }
    }

    func limitToAvailableSpace() {
        limit(to: .disk(available: folder.availableSpace))
    }

    private func evict(downTo limit: Int, now: Date) {
        for name: String in index.evict(downTo: limit, now: now) { remove(name) }
    }

    // MARK: - Files

    private static func name(of key: CacheKey) -> String {
        let text: String = "\(key.status.rawValue)\n\(key.partition.scheme)\n\(key.partition.domain)\n\(key.address)"
        let digest: Data = PlatformServices.backend.digest(Data(text.utf8), using: .sha256)
        return digest.map({ String(format: "%02x", $0) }).joined()
    }

    private func remove(_ name: String) {
        index.remove(name)
        do {
            try folder.remove(name)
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
