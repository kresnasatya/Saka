import Foundation

// MARK: - ResponseCache

public actor ResponseCache {
    public static let shared: ResponseCache = ResponseCache(memory: MemoryCache(budget: .memory))

    private static let secondsBetweenSpaceChecks: UInt64 = 600

    private typealias Write = (number: Int, task: Task<Void, Never>)

    private var memory: MemoryCache
    private var disk: DiskCache?
    private var order: RequestOrder = RequestOrder()
    private var writes: [CacheKey: Write] = [:]

    init(memory: MemoryCache) {
        self.memory = memory
    }

    func use(_ disk: DiskCache) {
        self.disk = disk
    }

    public func persist(in directory: URL) async {
        guard disk == nil else { return }
        guard let folder: DiskCacheFolder = DiskCacheFolder(lockedIn: directory) else {
            print("The disk cache is off, because", directory.path, "is used by another copy of Saka or cannot be written")
            return
        }
        let disk: DiskCache = DiskCache(folder: folder, budget: .disk(available: folder.availableSpace))
        self.disk = disk
        await disk.readFolder()
    }

    public func followAvailableSpace() async {
        while let disk: DiskCache {
            guard (try? await Task.sleep(nanoseconds: Self.secondsBetweenSpaceChecks * 1_000_000_000)) != nil else { return }
            await disk.limitToAvailableSpace()
        }
    }

    func get(_ key: CacheKey, now: Date = Date()) async -> CacheResponse? {
        if let answer: CacheResponse = memory.get(key, now: now) { return answer }
        guard let disk: DiskCache else { return nil }
        let ticket: RequestOrder.Ticket = order.begin(key)
        await writes[key]?.task.value
        let file: DiskCacheFile? = await disk.get(key, now: now)
        guard order.abandon(ticket) else { return memory.get(key, now: now) }
        guard let file: DiskCacheFile else { return nil }
        memory.update(key, with: file.response, until: file.lifetime.end, now: now)
        return file.response
    }

    func adapt(to pressure: MemoryPressure, now: Date = Date()) {
        memory.adapt(to: pressure, now: now)
    }

    // MARK: - Emptying

    public func empty() async -> Bool {
        forgetMemory()
        await finishWrites()
        let isEmpty: Bool = await disk?.empty() ?? true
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
        guard order.finish(ticket) else { return }
        memory.update(ticket.key, with: response, until: end, now: now)
        guard let disk: DiskCache else { return }
        let stored: CacheResponse? = response.forDisk
        let previous: Task<Void, Never>? = writes[ticket.key]?.task
        writes[ticket.key] = (ticket.number, Task(priority: .utility, operation: {
            await previous?.value
            await disk.update(ticket.key, with: stored ?? response, until: stored == nil ? nil : end, now: now)
            writeEnded(ticket)
        }))
    }

    // MARK: - Writing

    func finishWrites() async {
        for write: Write in writes.values { await write.task.value }
    }

    private func writeEnded(_ ticket: RequestOrder.Ticket) {
        if writes[ticket.key]?.number == ticket.number { writes[ticket.key] = nil }
    }
}
