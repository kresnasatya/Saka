import Foundation

// MARK: - SystemCache

enum SystemCache {
    private static let names: [String] = ["Cache.db", "Cache.db-shm", "Cache.db-wal", "fsCachedData"]

    static func availableSpace(at address: URL) -> Int? {
        var address: URL = address
        address.removeAllCachedResourceValues()
        let values: URLResourceValues? = try? address.resourceValues(forKeys: [.volumeAvailableCapacityForOpportunisticUsageKey])
        return values?.volumeAvailableCapacityForOpportunisticUsage.map({ Int($0) })
    }

    static func remove(in directory: URL) {
        for name: String in names { try? FileManager.default.removeItem(at: directory.appendingPathComponent(name)) }
    }
}
