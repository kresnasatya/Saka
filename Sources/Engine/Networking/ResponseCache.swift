import Foundation

// MARK: - ResponseCache

public actor ResponseCache {
    public static let shared: ResponseCache = ResponseCache(memory: MemoryCache(budget: .memory))

    private static let secondsBetweenSpaceChecks: UInt64 = 600

    private struct Disk {
        typealias Write = (number: Int, task: Task<Void, Never>)

        let cache: DiskCache
        var writes: [CacheKey: Write] = [:]
    }

    private var memory: MemoryCache
    private var disk: Disk?
    private var order: RequestOrder = RequestOrder()
    private var log: CacheStatisticsLog

    var statistics: CacheStatistics { log.statistics }

    init(memory: MemoryCache, statisticsSaveDelay: Duration = .seconds(2)) {
        self.memory = memory
        self.log = CacheStatisticsLog(saveDelay: statisticsSaveDelay)
    }

    func use(_ disk: DiskCache) {
        self.disk = Disk(cache: disk)
    }

    public func persist(in directory: URL) async {
        guard disk == nil else { return }
        guard let folder: DiskCacheFolder = DiskCacheFolder(lockedIn: directory) else {
            print("The disk cache is off, because", directory.path, "is used by another copy of Saka or cannot be written")
            return
        }
        let disk: DiskCache = DiskCache(folder: folder, budget: .disk(available: folder.availableSpace))
        use(disk)
        log.open(directory.appendingPathComponent("statistics.json"))
        await disk.readFolder()
    }

    public func followAvailableSpace() async {
        while let disk: DiskCache = disk?.cache {
            guard (try? await Task.sleep(nanoseconds: Self.secondsBetweenSpaceChecks * 1_000_000_000)) != nil else { return }
            await disk.limitToAvailableSpace()
        }
    }

    func get(_ key: CacheKey, now: Date = Date()) async -> CacheResponse? {
        if let answer: CacheResponse = memory.get(key, now: now) { return counted(answer, as: .memoryHit) }
        guard let disk: DiskCache = disk?.cache else { return nil }
        let ticket: RequestOrder.Ticket = order.begin(key)
        await self.disk?.writes[key]?.task.value
        let file: DiskCacheFile? = await disk.get(key, now: now)
        guard order.abandon(ticket) else { return memory.get(key, now: now).map({ counted($0, as: .memoryHit) }) }
        guard let file: DiskCacheFile else { return nil }
        count(memory.update(key, with: file.response, until: file.lifetime.end, now: now), as: .removedFromMemory)
        return counted(file.response, as: .diskHit)
    }

    func adapt(to pressure: MemoryPressure, now: Date = Date()) {
        memory.adapt(to: pressure, now: now)
    }

    // MARK: - Emptying

    public func empty() async -> Bool {
        forgetMemory()
        await finishWrites()
        let isEmpty: Bool = await disk?.cache.empty() ?? true
        forgetMemory()
        return isEmpty
    }

    private func forgetMemory() {
        memory.removeAll()
        order.outdateOpenRequests()
    }

    // MARK: - Requests

    func begin(_ key: CacheKey) -> RequestOrder.Ticket {
        return order.begin(key)
    }

    func cancel(_ ticket: RequestOrder.Ticket) {
        order.abandon(ticket)
    }

    // RFC 9111 §4: the newest answer replaces the old one, also when it has no lifetime and cannot be kept.
    func finish(_ ticket: RequestOrder.Ticket, with response: CacheResponse, until end: Date?, now: Date = Date()) {
        _ = counted(response, as: .download)
        if end == nil { _ = counted(response, as: .notKept) }
        guard order.finish(ticket) else { return }
        count(memory.update(ticket.key, with: response, until: end, now: now), as: .removedFromMemory)
        guard let disk: Disk else { return }
        let stored: CacheResponse? = response.forDisk
        let previous: Task<Void, Never>? = disk.writes[ticket.key]?.task
        self.disk?.writes[ticket.key] = (ticket.number, Task(priority: .utility, operation: {
            await previous?.value
            let removed: CacheStatistics.Tally =
                await disk.cache.update(ticket.key, with: stored ?? response, until: stored == nil ? nil : end, now: now)
            count(removed, as: .removedFromDisk)
            writeEnded(ticket)
        }))
    }

    // MARK: - Writing

    func finishWrites() async {
        for write: Disk.Write in (disk?.writes ?? [:]).values { await write.task.value }
    }

    private func writeEnded(_ ticket: RequestOrder.Ticket) {
        if disk?.writes[ticket.key]?.number == ticket.number { disk?.writes[ticket.key] = nil }
    }

    // MARK: - Counting

    func saveStatistics() {
        log.save()
    }

    private func counted(_ response: CacheResponse, as event: CacheStatistics.Event) -> CacheResponse {
        count(CacheStatistics.Tally(count: 1, bytes: response.body.count), as: event)
        return response
    }

    private func count(_ tally: CacheStatistics.Tally, as event: CacheStatistics.Event) {
        log.add(tally, to: event)
        guard log.startsWaitingToSave() else { return }
        let delay: Duration = log.saveDelay
        Task(priority: .utility, operation: { [weak self] in
            try? await Task.sleep(for: delay)
            await self?.saveStatistics()
        })
    }
}
