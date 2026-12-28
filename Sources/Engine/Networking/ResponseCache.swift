import Foundation

struct CacheResponse {
    let status: Int
    let headers: [String: String]
    let body: Data
    let redirectedTo: String?
}

// MARK: - CacheEntry

struct CacheEntry {
    let response: CacheResponse
    let timestamp: Date
    let maxAge: Int

    init(_ response: CacheResponse, maxAge: Int, now: Date = Date()) {
        self.response = response
        self.timestamp = now
        self.maxAge = maxAge
    }
}

// MARK: - CacheKey

// draft-ietf-httpbis-rfc6265bis-22 §5.8.3: the status decides which cookies go along, so an answer
// for one status may not fit another.
struct CacheKey: Hashable {
    let address: String
    let status: SameSiteStatus
}

// MARK: - ResponseCache

actor ResponseCache {
    static let shared: ResponseCache = ResponseCache()

    private var storage: [CacheKey: CacheEntry] = [:]

    func get(_ key: CacheKey) -> CacheResponse? {
        guard let entry = storage[key] else { return nil }
        if entry.maxAge >= 0 {
            let age: TimeInterval = Date().timeIntervalSince(entry.timestamp)
            if age > Double(entry.maxAge) {
                storage.removeValue(forKey: key)
                return nil
            }
        }

        return entry.response
    }

    func set(_ key: CacheKey, response: CacheResponse, maxAge: Int) {
        storage[key] = CacheEntry(response, maxAge: maxAge)
    }
}
