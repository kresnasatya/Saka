import Foundation

// MARK: - CacheStatisticsLog

struct CacheStatisticsLog {
    let saveDelay: Duration
    private(set) var statistics: CacheStatistics = CacheStatistics(since: Date())
    private var file: URL?
    private var isSaveWaiting: Bool = false

    init(saveDelay: Duration) {
        self.saveDelay = saveDelay
    }

    mutating func open(_ file: URL) {
        self.file = file
        guard let data: Data = try? Data(contentsOf: file), let saved: CacheStatistics = try? JSONDecoder().decode(CacheStatistics.self, from: data)
        else { return }
        statistics.continueFrom(saved)
    }

    mutating func add(_ tally: CacheStatistics.Tally, to event: CacheStatistics.Event) {
        if tally.count > 0 { statistics.add(tally, to: event) }
    }

    mutating func startsWaitingToSave() -> Bool {
        guard file != nil, !isSaveWaiting else { return false }
        isSaveWaiting = true
        return true
    }

    mutating func save() {
        isSaveWaiting = false
        guard let file: URL else { return }
        do {
            try JSONEncoder().encode(statistics).write(to: file, options: .atomic)
        } catch {
            print("Could not save the cache statistics to", file.path, "-", error.localizedDescription)
        }
    }
}
